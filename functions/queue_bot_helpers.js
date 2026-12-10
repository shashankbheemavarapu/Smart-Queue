/**
 * Pure queue wait-time and rule-based QueueBot helpers shared by
 * Cloud Functions (`functions/index.js`) and Node unit tests.
 */

function estimateQueueWaitMinutes(waitingCount, avgServiceMinutes = 5) {
  const waiting = Math.max(0, Number(waitingCount || 0));
  const avg = Math.max(1, Number(avgServiceMinutes || 5));
  return waiting * avg;
}

function buildRuleBasedReply(message, queues) {
  const q = String(message || "").toLowerCase();
  if (q.includes("book") || q.includes("how")) {
    return (
      "To join a queue or book a slot: open Services, choose Hospital/Temple/Restaurant/Govt Office/Bus Pass, pick a venue, and tap Join Queue or Book Appointment.\n\n" +
      "(Rule-based assistant from QueueBot backend)"
    );
  }
  if (Array.isArray(queues) && queues.length > 0) {
    const sorted = [...queues].sort(
      (a, b) => a.estimatedMinutes - b.estimatedMinutes
    );
    const lines = sorted
      .slice(0, 3)
      .map(
        (item) =>
          `- ${item.placeName} (${item.category}): ~${item.estimatedMinutes}m wait (${item.waitingCount} waiting, serving ${item.nowServing})`
      );
    return (
      `Live Firestore queues:\n${lines.join("\n")}\n\n` +
      "(Rule-based assistant from QueueBot backend)"
    );
  }
  return "No active queues in Firestore yet. Browse Nearby Services to create the first token!";
}

module.exports = {
  estimateQueueWaitMinutes,
  buildRuleBasedReply,
};
