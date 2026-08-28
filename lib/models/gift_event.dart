class GiftEvent {
  final String giftId;
  final String giftName;
  final String senderId;
  final String senderName;
  final String receiverHostId;
  final int points;
  final int timestamp;

  const GiftEvent({
    required this.giftId,
    required this.giftName,
    required this.senderId,
    required this.senderName,
    required this.receiverHostId,
    required this.points,
    required this.timestamp,
  });

  factory GiftEvent.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['giftValue'] ?? json['points'] ?? 0;
    return GiftEvent(
      giftId: json['giftId']?.toString() ?? '',
      giftName: json['giftName']?.toString() ?? 'Gift',
      senderId: json['senderId']?.toString() ?? '',
      senderName: json['senderName']?.toString() ?? 'Anonymous',
      receiverHostId: json['receiverHostId']?.toString() ?? '',
      points: rawPoints is int ? rawPoints : (int.tryParse(rawPoints.toString()) ?? 0),
      timestamp: json['timestamp'] is int
          ? json['timestamp'] as int
          : (int.tryParse(json['timestamp']?.toString() ?? '') ?? DateTime.now().millisecondsSinceEpoch),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'giftId': giftId,
      'giftName': giftName,
      'senderId': senderId,
      'senderName': senderName,
      'receiverHostId': receiverHostId,
      'giftValue': points,
      'timestamp': timestamp,
    };
  }

  @override
  String toString() => 'GiftEvent($senderName sent $giftName to $receiverHostId (+$points pts))';
}
