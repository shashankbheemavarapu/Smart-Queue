class TempleQueueModel {
  final String queueId, templeId, queueType, currentToken;
  final int waitingCount, estimatedDarshanTime;
  TempleQueueModel({
    required this.queueId,
    required this.templeId,
    required this.queueType,
    required this.currentToken,
    required this.waitingCount,
    required this.estimatedDarshanTime,
  });
  factory TempleQueueModel.fromJson(Map<String, dynamic> j, String id) =>
      TempleQueueModel(
        queueId: id,
        templeId: j['templeId'] ?? '',
        queueType: j['queueType'] ?? '',
        currentToken: j['currentToken'] ?? '',
        waitingCount: j['waitingCount'] ?? 0,
        estimatedDarshanTime: j['estimatedDarshanTime'] ?? 0,
      );
}
