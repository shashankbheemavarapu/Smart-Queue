const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const admin = require("firebase-admin");
const { GoogleGenerativeAI } = require("@google/generative-ai");

if (!admin.apps.length) {
  admin.initializeApp();
}

// Configure via: firebase functions:secrets:set GEMINI_API_KEY
const geminiApiKey = defineSecret("GEMINI_API_KEY");

exports.queueBot = onRequest(
  {
    cors: true,
    secrets: [geminiApiKey],
    region: "us-central1",
  },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "Method not allowed. Use POST." });
      return;
    }

    const message = String(req.body?.message || "").trim();
    if (!message) {
      res.status(400).json({ error: "Missing 'message' in request body." });
      return;
    }

    const latitude = req.body?.latitude;
    const longitude = req.body?.longitude;

    // Fetch live Firestore queue docs to ground QueueBot answers.
    let queueSummaries = [];
    try {
      const snap = await admin.firestore().collection("queues").limit(10).get();
      queueSummaries = snap.docs.map((doc) => {
        const d = doc.data();
        const waiting = Number(d.waitingCount || 0);
        const avg = Number(d.avgServiceMinutes || 5);
        return {
          placeName: d.placeName || doc.id,
          category: d.category || "Service",
          nowServing: `${d.prefix || "Q"}-${d.nowServingNumber || 0}`,
          waitingCount: waiting,
          estimatedMinutes: waiting * avg,
        };
      });
    } catch (err) {
      console.error("Failed to read queues for context:", err);
    }

    const apiKey = geminiApiKey.value();
    if (!apiKey) {
      res.status(200).json({
        reply: buildRuleBasedReply(message, queueSummaries),
        source: "rule_based_fallback",
      });
      return;
    }

    try {
      const genAI = new GoogleGenerativeAI(apiKey);
      const model = genAI.getGenerativeModel({ model: "gemini-2.0-flash" });
      const contextLines = queueSummaries.length
        ? queueSummaries
            .map(
              (q) =>
                `- ${q.placeName} (${q.category}): ~${q.estimatedMinutes} mins wait, ${q.waitingCount} waiting, now serving ${q.nowServing}`
            )
            .join("\n")
        : "No queue documents are currently active.";

      const prompt = [
        "You are QueueBot, the assistant for SmartQueue.",
        "Keep answers concise, factual, and based ONLY on the live queue data below when quoting numbers.",
        latitude && longitude
          ? `User coordinates: ${latitude}, ${longitude}`
          : "User coordinates: unknown",
        "Live queues in Firestore:",
        contextLines,
        "",
        `User message: ${message}`,
      ].join("\n");

      const result = await model.generateContent(prompt);
      const reply = result.response.text();
      res.status(200).json({
        reply: reply || buildRuleBasedReply(message, queueSummaries),
        source: "cloud_function_gemini",
      });
    } catch (err) {
      console.error("Gemini error, using rule-based fallback:", err);
      res.status(200).json({
        reply: buildRuleBasedReply(message, queueSummaries),
        source: "rule_based_fallback",
      });
    }
  }
);

function buildRuleBasedReply(message, queues) {
  const q = message.toLowerCase();
  if (q.includes("book") || q.includes("how")) {
    return (
      "To join a queue or book a slot: open Services, choose Hospital/Temple/Restaurant/Govt Office, pick a venue, and tap Join Queue or Book Appointment.\n\n" +
      "(Rule-based assistant from QueueBot backend)"
    );
  }
  if (queues.length > 0) {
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
