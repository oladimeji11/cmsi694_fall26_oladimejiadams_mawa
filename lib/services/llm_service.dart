import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// DTO representing the response result from an LLM prompt request.
class LlmResult {
  final String text;
  final String activeModel;
  final bool isSuccess;

  /// True when trying again soon may help (empty reply, busy/5xx). False for
  /// timeouts (the resident already waited), offline, bad or missing key.
  final bool retryable;

  const LlmResult({
    required this.text,
    required this.activeModel,
    required this.isSuccess,
    this.retryable = false,
  });
}

/// Service responsible for communicating with open-weight AI models via the OpenRouter Cloud API.
class LlmService {
  /// Primary model: Gemma 4 26B A4B, paid endpoint (fast, about $0.0003 per
  /// briefing). The `:free` variants share a slow, rate-limited queue and
  /// often time out or return empty replies.
  static const String modelName = 'google/gemma-4-26b-a4b-it';

  /// OpenRouter tries these in order, in the same request, if the primary
  /// model is down: a paid Gemini model first, then a free Gemma model.
  static const List<String> fallbackModels = [
    'google/gemini-2.5-flash-lite',
    'google/gemma-4-31b-it:free',
  ];
  static const String fallbackModelName = 'google/gemini-2.5-flash-lite';
  static const String providerName = 'OpenRouter Cloud API Gateway (Gemma 4 with Gemini fallback)';
  static const Duration requestTimeout = Duration(seconds: 30);
  static const String defaultTestPrompt =
      'Provide a 2-sentence plain-language environmental safety message for a resident in Los Angeles.';

  /// API key injected securely at build/run time via `--dart-define=OPENROUTER_API_KEY=your_key`.
  static const String openRouterApiKey =
      String.fromEnvironment('OPENROUTER_API_KEY');

  final http.Client _client;

  LlmService({http.Client? client}) : _client = client ?? http.Client();

  /// Returns true if an OpenRouter API key was passed at build time via --dart-define.
  bool get hasApiKey => openRouterApiKey.isNotEmpty;

  /// Sends a prompt to OpenRouter (primary free model with fallbacks) and returns the LlmResult.
  Future<LlmResult> sendTestPrompt({
    String prompt = defaultTestPrompt,
    String? targetModel,
  }) async {
    if (!hasApiKey) {
      return const LlmResult(
        text: 'OpenRouter API key is missing. Pass --dart-define=OPENROUTER_API_KEY=your_key at build time.',
        activeModel: modelName,
        isSuccess: false,
      );
    }

    final modelToUse = targetModel ?? modelName;

    try {
      final url = Uri.parse('https://openrouter.ai/api/v1/chat/completions');
      final headers = {
        'Authorization': 'Bearer $openRouterApiKey',
        'Content-Type': 'application/json',
        'HTTP-Referer':
            'https://github.com/oladimeji11/cmsi694_fall26_oladimejiadams_mawa',
        'X-Title': 'MAWA Environmental App',
      };

      final body = json.encode({
        'model': modelToUse,
        'models': [modelToUse, ...fallbackModels.where((m) => m != modelToUse)],
        'messages': [
          {
            'role': 'user',
            'content': prompt,
          }
        ],
      });

      final response = await _client
          .post(url, headers: headers, body: body)
          .timeout(requestTimeout);

      if (response.statusCode == 200) {
        final jsonMap = json.decode(response.body) as Map<String, dynamic>;
        final returnedModel = (jsonMap['model'] as String?) ?? modelToUse;
        final choices = jsonMap['choices'] as List<dynamic>?;
        if (choices != null && choices.isNotEmpty) {
          final message = choices[0]['message'] as Map<String, dynamic>?;
          final content = message?['content'] as String?;
          if (content != null && content.isNotEmpty) {
            return LlmResult(
              text: content.trim(),
              activeModel: returnedModel,
              isSuccess: true,
            );
          }
        }
        // The free router sometimes returns no text (e.g. a reasoning model
        // used its whole budget thinking). Try the fallback model once.
        if (modelToUse != fallbackModelName) {
          debugPrint(
            'MAWA OpenRouter empty response from $returnedModel. Retrying with fallback model $fallbackModelName...',
          );
          return await sendTestPrompt(
            prompt: prompt,
            targetModel: fallbackModelName,
          );
        }
        return LlmResult(
          text: 'Received empty response from model.',
          activeModel: returnedModel,
          isSuccess: false,
          retryable: true,
        );
      } else if (response.statusCode == 429 && modelToUse != fallbackModelName) {
        debugPrint(
          'MAWA OpenRouter 429 Rate Limit on $modelToUse. Automatically retrying with fallback model $fallbackModelName...',
        );
        return await sendTestPrompt(
          prompt: prompt,
          targetModel: fallbackModelName,
        );
      } else {
        String errorText = 'Unable to connect to AI model (HTTP ${response.statusCode}).';
        try {
          final errorMap = json.decode(response.body) as Map<String, dynamic>;
          final errorObj = errorMap['error'];
          if (errorObj is Map && errorObj['message'] != null) {
            errorText = 'OpenRouter Error (${response.statusCode}): ${errorObj['message']}';
          }
        } catch (_) {}
        if (response.statusCode == 401) {
          errorText = 'Unauthorized: Invalid OpenRouter API Key.';
        }
        return LlmResult(
          text: errorText,
          activeModel: modelToUse,
          isSuccess: false,
          retryable: response.statusCode == 429 || response.statusCode >= 500,
        );
      }
    } on TimeoutException catch (_) {
      return LlmResult(
        text: 'AI response timed out. Tap Refresh Briefing to try again.',
        activeModel: modelToUse,
        isSuccess: false,
      );
    } on SocketException catch (_) {
      return LlmResult(
        text: 'Network connection offline or unreachable.',
        activeModel: modelToUse,
        isSuccess: false,
      );
    } on http.ClientException catch (_) {
      return LlmResult(
        text: 'Network client error connecting to OpenRouter API.',
        activeModel: modelToUse,
        isSuccess: false,
      );
    } catch (e) {
      debugPrint('MAWA OpenRouter LLM API Error: $e');
      return LlmResult(
        text: 'Unable to connect to AI model.',
        activeModel: modelToUse,
        isSuccess: false,
      );
    }
  }
}
