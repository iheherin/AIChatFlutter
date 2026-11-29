import 'chat_service.dart';

class ChatMessage {
  final String content;
  final bool isUser;
  final DateTime timestamp;
  final String? modelId;
  final int? tokens;
  final double? cost;
  final ChatService? service;

  ChatMessage(
      {required this.content,
      required this.isUser,
      DateTime? timestamp,
      this.modelId,
      this.tokens,
      this.cost,
      this.service})
      : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'content': content,
        'isUser': isUser,
        'timestamp': timestamp.toIso8601String(),
        'modelId': modelId,
        'tokens': tokens,
        'cost': cost,
        'service': service?.name,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        content: json['content'] as String,
        isUser: json['isUser'] as bool,
        timestamp: DateTime.parse(json['timestamp'] as String),
        modelId: json['modelId'] as String?,
        tokens: json['tokens'] as int?,
        cost: (json['cost'] as num?)?.toDouble(),
        service: ChatService.fromName(json['service']),
      );

  String get cleanContent => content.trim();
}
