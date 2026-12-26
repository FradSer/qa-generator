import { expect, test } from "bun:test";
import { WorkerPool } from "../../workers/worker-pool";

test("one worker drains queued tasks, including after a failed post", async () => {
  const original = Object.getOwnPropertyDescriptor(globalThis, "Worker")!;
  class EchoWorker {
    onmessage?: (event: { data: unknown }) => void;
    postMessage(message: unknown) {
      if (message === null) throw new Error("cannot post");
      queueMicrotask(() => this.onmessage?.({ data: message }));
    }
    terminate() {}
  }

  Object.defineProperty(globalThis, "Worker", {
    configurable: true,
    value: EchoWorker,
  });
  try {
    const pool = new WorkerPool(1, "unused");
    try {
      const results = await Promise.allSettled([
        pool.execute("first"),
        pool.execute(null),
        pool.execute("third"),
      ]);
      expect(results[0]).toEqual({ status: "fulfilled", value: "first" });
      expect(results[1]).toMatchObject({
        status: "rejected",
        reason: new Error("cannot post"),
      });
      expect(results[2]).toEqual({ status: "fulfilled", value: "third" });
      expect(pool.getMetrics()).toMatchObject({
        tasksCompleted: 2,
        tasksQueued: 0,
        queueLength: 0,
      });
    } finally {
      pool.terminate();
    }
  } finally {
    Object.defineProperty(globalThis, "Worker", original);
  }
});
