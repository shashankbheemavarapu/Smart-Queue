const test = require("node:test");
const assert = require("node:assert/strict");
const {
  buildRuleBasedReply,
  estimateQueueWaitMinutes,
} = require("./queue_bot_helpers");

test("estimateQueueWaitMinutes computes non-negative wait accurately", () => {
  assert.equal(estimateQueueWaitMinutes(0, 5), 0);
  assert.equal(estimateQueueWaitMinutes(-2, 5), 0);
  assert.equal(estimateQueueWaitMinutes(4, 6), 24);
});

test("buildRuleBasedReply picks shortest queue and explains booking", () => {
  const queues = [
    {
      placeName: "Busy Hospital",
      category: "Hospital",
      estimatedMinutes: 40,
      waitingCount: 8,
      nowServing: "H-2",
    },
    {
      placeName: "Fast Clinic",
      category: "Hospital",
      estimatedMinutes: 5,
      waitingCount: 1,
      nowServing: "H-1",
    },
  ];
  const shortestReply = buildRuleBasedReply("shortest hospital wait", queues);
  assert.ok(shortestReply.includes("Fast Clinic"));

  const bookReply = buildRuleBasedReply("how to book", queues);
  assert.ok(bookReply.toLowerCase().includes("services"));
});
