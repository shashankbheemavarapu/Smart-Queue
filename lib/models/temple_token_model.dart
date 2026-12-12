class TempleTokenModel {
  final String tokenId,
      userId,
      templeId,
      queueType,
      tokenNumber,
      qrCode,
      status;
  final DateTime darshanTime;
  TempleTokenModel({
    required this.tokenId,
    required this.userId,
    required this.templeId,
    required this.queueType,
    required this.tokenNumber,
    required this.qrCode,
    required this.status,
    required this.darshanTime,
  });
}
