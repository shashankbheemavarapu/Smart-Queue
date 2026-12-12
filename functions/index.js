const { onRequest } = require("firebase-functions/v2/https");
const {
  onDocumentCreated,
  onDocumentUpdated,
} = require("firebase-functions/v2/firestore");
const { defineSecret } = require("firebase-functions/params");
const admin = require("firebase-admin");
const { GoogleGenerativeAI } = require("@google/generative-ai");
const {
  buildRuleBasedReply,
  estimateQueueWaitMinutes,
} = require("./queue_bot_helpers");

if (!admin.apps.length) {
  admin.initializeApp();
}

// Configure via: firebase functions:secrets:set GEMINI_API_KEY
const geminiApiKey = defineSecret("GEMINI_API_KEY");

async function sendUserNotification(userId, title, body, data = {}) {
  if (!userId) return;
  const userSnap = await admin.firestore().collection("users").doc(userId).get();
  if (!userSnap.exists) return;
  const uData = userSnap.data() || {};
  if (uData.notificationsEnabled === false) return;
  const tokens = Array.isArray(uData.fcmTokens)
    ? uData.fcmTokens.filter((t) => typeof t === "string" && t.length > 0)
    : [];
  if (tokens.length === 0) return;

  await admin.messaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
    android: {
      priority: "high",
      notification: {
        channelId: "smartqueue_high_importance",
      },
    },
    data: Object.fromEntries(
      Object.entries(data).map(([k, v]) => [k, String(v)])
    ),
  });
}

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
          estimatedMinutes: estimateQueueWaitMinutes(waiting, avg),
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

// Trusted backend notification triggers (deployed only when Cloud Functions / Blaze is enabled).
exports.onTokenCreatedNotify = onDocumentCreated(
  "tokens/{tokenId}",
  async (event) => {
    const data = event.data?.data();
    if (!data) return;
    await sendUserNotification(
      data.userId,
      "Queue Token Confirmed",
      `Token ${data.tokenNumber} issued for ${data.placeName}. Est. wait: ${data.estimatedWaitMinutes || 5} mins.`,
      {
        kind: "booking_confirmed",
        tokenId: event.params.tokenId,
        placeId: data.placeId || "",
      }
    );
  }
);

exports.onTokenUpdatedNotify = onDocumentUpdated(
  "tokens/{tokenId}",
  async (event) => {
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (!before || !after || before.status === after.status) return;

    if (after.status === "serving") {
      await sendUserNotification(
        after.userId,
        "Your Token is Called!",
        `Proceed to counter for ${after.tokenNumber} at ${after.placeName}.`,
        {
          kind: "token_called",
          tokenId: event.params.tokenId,
          placeId: after.placeId || "",
        }
      );
    } else if (after.status === "cancelled") {
      await sendUserNotification(
        after.userId,
        "Token Cancelled",
        `Token ${after.tokenNumber} at ${after.placeName} has been cancelled.`,
        {
          kind: "token_cancelled",
          tokenId: event.params.tokenId,
          placeId: after.placeId || "",
        }
      );
    }
  }
);

exports.onQueueAdvanceNotify = onDocumentUpdated(
  "queues/{placeId}",
  async (event) => {
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (!before || !after) return;
    const prevServing = Number(before.nowServingNumber || 0);
    const nextServing = Number(after.nowServingNumber || 0);
    if (nextServing <= prevServing) return;

    const snap = await admin
      .firestore()
      .collection("tokens")
      .where("placeId", "==", event.params.placeId)
      .where("status", "==", "waiting")
      .get();

    for (const doc of snap.docs) {
      const t = doc.data();
      const ahead = Number(t.positionNumber || 0) - nextServing - 1;
      if (ahead >= 0 && ahead <= 2) {
        await sendUserNotification(
          t.userId,
          "Turn Approaching!",
          `Only ${ahead + 1} spot(s) left before ${t.tokenNumber} at ${after.placeName}.`,
          {
            kind: "turn_approaching",
            tokenId: doc.id,
            placeId: event.params.placeId,
          }
        );
      }
    }
  }
);

exports._helpers = { buildRuleBasedReply, estimateQueueWaitMinutes };
