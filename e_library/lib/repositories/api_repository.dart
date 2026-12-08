import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class ApiFailure implements Exception {
  final String message;
  final int? status;
  final Map<String, String> fields;
  final bool cancelled;
  ApiFailure(
    this.message, {
    this.status,
    this.fields = const {},
    this.cancelled = false,
  });
  @override
  String toString() => message;
}

class ApiRepository {
  /// Адрес API берётся из --dart-define=API_BASE_URL=...
  /// Если параметр не передан, используется локальный сервер из README
  /// (python server/app.py --port 8080). Пустой baseUrl отправлял бы запросы
  /// на адрес самого Flutter-приложения, и вместо JSON приходил index.html.
  static const String defaultBaseUrl = 'http://localhost:8080/api';
  final Dio _dio;
  CancelToken? _listToken;
  final Map<String, Future<List<Map<String, dynamic>>>> _references = {};
  ApiRepository({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: const String.fromEnvironment(
                'API_BASE_URL',
                defaultValue: defaultBaseUrl,
              ),
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 10),
              sendTimeout: const Duration(seconds: 10),
            ),
          ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (kDebugMode) debugPrint('${options.method} ${options.uri}');
          handler.next(options);
        },
        onResponse: (response, handler) {
          if (kDebugMode) {
            debugPrint(
              '${response.requestOptions.method} ${response.requestOptions.uri} → ${response.statusCode}',
            );
          }
          handler.next(response);
        },
        onError: (error, handler) {
          if (kDebugMode) {
            debugPrint(
              '${error.requestOptions.method} ${error.requestOptions.uri} → ${error.response?.statusCode ?? "network"}',
            );
          }
          handler.next(error.copyWith(error: _convert(error)));
        },
      ),
    );
  }
  ApiFailure _convert(DioException e) {
    if (CancelToken.isCancel(e)) {
      return ApiFailure('Запрос отменён', cancelled: true);
    }
    final status = e.response?.statusCode;
    final body = e.response?.data;
    final map = body is Map ? body : const {};
    return ApiFailure(
      map['message']?.toString() ??
          (status == null
              ? 'Сервер недоступен. Проверьте соединение и запуск API.'
              : 'Ошибка сервера ($status). Повторите запрос.'),
      status: status,
      fields: map['errors'] is Map
          ? {
              for (final entry in (map['errors'] as Map).entries)
                entry.key.toString(): entry.value is List
                    ? (entry.value as List).join(', ')
                    : entry.value.toString(),
            }
          : const {},
    );
  }

  Future<dynamic> _request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? query,
    dynamic body,
    CancelToken? cancel,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _dio.request(
          path,
          queryParameters: query,
          data: body,
          cancelToken: cancel,
          options: Options(method: method),
        );
        final data = response.data;
        if (data is! Map) {
          // Ответ не JSON: обычно это index.html веб-сервера, если запрос
          // ушёл не в API (например, API_BASE_URL не задан).
          final type =
              response.headers.value(Headers.contentTypeHeader) ?? 'без типа';
          throw ApiFailure(
            'Адрес API отвечает не JSON (HTTP ${response.statusCode}, $type). '
            'Проверьте, что API запущен и указан его адрес: '
            '--dart-define=API_BASE_URL=http://localhost:8080/api. '
            'Текущий запрос: ${response.requestOptions.uri}',
            status: response.statusCode,
          );
        }
        return data;
      } on DioException catch (e) {
        final failure = e.error is ApiFailure
            ? e.error as ApiFailure
            : _convert(e);
        final transient =
            e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout;
        if (method == 'GET' && transient && !failure.cancelled && attempt < 2) {
          await Future<void>.delayed(
            Duration(milliseconds: 300 * (1 << attempt)),
          );
          if (cancel?.isCancelled ?? false) {
            throw ApiFailure('Запрос отменён', cancelled: true);
          }
          continue;
        }
        throw failure;
      }
    }
  }

  void cancelList() => _listToken?.cancel();
  Future<Map<String, dynamic>> list(
    String type,
    Map<String, String> query,
  ) async {
    cancelList();
    _listToken = CancelToken();
    return Map<String, dynamic>.from(
      await _request('/$type', query: query, cancel: _listToken),
    );
  }

  Future<Map<String, dynamic>> get(String type, String id) async =>
      Map<String, dynamic>.from(await _request('/$type/$id'));
  Future<void> save(String type, String? id, Map<String, dynamic> data) async {
    await _request(
      '/$type${id == null ? '' : '/$id'}',
      method: id == null ? 'POST' : 'PUT',
      body: {'data': data},
    );
    _references.remove(type);
  }

  Future<void> remove(
    String type,
    List<String> ids, {
    bool hard = false,
    bool restore = false,
  }) async {
    if (!hard && !restore) {
      await _request('/$type/bulk-delete', method: 'POST', body: {'ids': ids});
    } else {
      for (final id in ids) {
        await _request(
          '/$type/$id${restore ? '/restore' : ''}',
          method: restore ? 'POST' : 'DELETE',
          query: hard ? {'hard': 'true'} : null,
        );
      }
    }
    _references.remove(type);
  }

  Future<void> sell(String id) async {
    await _request('/products/$id/sell', method: 'POST');
  }

  Future<List<Map<String, dynamic>>> references(String type) {
    return _references.putIfAbsent(type, () async {
      try {
        final result = await _request('/$type/references');
        final items = result['items'];
        if (items is! List) {
          throw ApiFailure('Неожиданный формат ответа справочника «$type»');
        }
        return items
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {
        _references.remove(type);
        rethrow;
      }
    });
  }

  void dispose() {
    cancelList();
    _dio.close();
  }
}
