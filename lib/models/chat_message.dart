class ChatMessage {
  final String senderId;
  final String senderName;
  final String message;
  final String? avatarUrl;
  final int timestamp;

  const ChatMessage({
    required this.senderId,
    required this.senderName,
    required this.message,
    this.avatarUrl,
    required this.timestamp,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      senderId: json['senderId']?.toString() ?? '',
      senderName: json['senderName']?.toString() ?? 'Anonymous',
      message: json['messageText']?.toString() ?? json['message']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString(),
      timestamp: json['timestamp'] is int
          ? json['timestamp'] as int
          : (int.tryParse(json['timestamp']?.toString() ?? '') ?? DateTime.now().millisecondsSinceEpoch),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'senderId': senderId,
      'senderName': senderName,
      'messageText': message,
      'avatarUrl': avatarUrl,
      'timestamp': timestamp,
    };
  }

  @override
  String toString() => 'ChatMessage($senderName: $message)';
}
