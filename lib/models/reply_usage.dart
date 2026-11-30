import 'chat_service.dart';

class ReplyUsage {
  const ReplyUsage(this.tokens, this.cost);
  final int? tokens;
  final double? cost;

  factory ReplyUsage.fromResponse(
      ChatService service, Map? usage, Map? pricing) {
    final input = int.tryParse('${usage?['prompt_tokens']}');
    final output = int.tryParse('${usage?['completion_tokens']}');
    final tokens = int.tryParse('${usage?['total_tokens']}') ??
        (input == null || output == null ? null : input + output);
    if (service == ChatService.ollama) return ReplyUsage(tokens, null);
    final cost = double.tryParse('${usage?['total_cost'] ?? usage?['cost']}');
    if (cost != null || service == ChatService.vseGpt) {
      return ReplyUsage(tokens, cost);
    }
    final inputRate = double.tryParse('${pricing?['prompt']}');
    final outputRate = double.tryParse('${pricing?['completion']}');
    return ReplyUsage(
        tokens,
        input == null ||
                output == null ||
                inputRate == null ||
                outputRate == null ||
                inputRate < 0 ||
                outputRate < 0
            ? null
            : input * inputRate + output * outputRate);
  }
}
