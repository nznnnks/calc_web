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

/// Источник access-токена и логики обновления сессии. Реализуется
/// AuthController, чтобы сетевой слой мог прозрачно обновлять токен по 401.
abstract class TokenStore {
  String? get accessToken;
  Future<bool> refresh();
  void expireSession();
}

class ApiRepository {
  /// Адрес API берётся из --dart-define=API_BASE_URL=...
  /// Если параметр не передан, используется локальный сервер из README
  /// (python server/app.py --port 8080).
  static const String defaultBaseUrl = 'http://localhost:8080/api';
  final Dio _dio;
  late final TokenStore? _tokenStore;
  CancelToken? _listToken;
  final Map<String, Future<List<Map<String, dynamic>>>> _references = {};

  ApiRepository({Dio? dio, TokenStore? tokenStore})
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
    _tokenStore = tokenStore;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _tokenStore?.accessToken;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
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
          _handleUnauthorized(error, handler);
        },
      ),
    );
  }

  /// При 401 (кроме самих адресов /auth/*) пробуем один раз обновить токен
  /// и повторить запрос прозрачно. Если обновить не удалось — завершаем
  /// сессию (AuthController.logout) и отдаём ошибку, не зацикливаясь:
  /// у повторного запроса стоит флаг `_authRetried`, а адреса /auth/* из
  /// этой логики исключены.
  Future<void> _handleUnauthorized(
    DioException error,
    ErrorInterceptorHandler handler,
  ) async {
    final status = error.response?.statusCode;
    final path = error.requestOptions.path;
    final isAuthEndpoint = path.startsWith('/auth/');
    final alreadyRetried = error.requestOptions.extra['_authRetried'] == true;
    final store = _tokenStore;
    if (status == 401 && !alreadyRetried && !isAuthEndpoint && store != null) {
      final ok = await store.refresh();
      if (ok) {
        final opts = error.requestOptions;
        opts.extra['_authRetried'] = true;
        opts.headers['Authorization'] = 'Bearer ${store.accessToken}';
        try {
          final response = await _dio.fetch(opts);
          handler.resolve(response);
        } catch (e) {
          handler.next(e is DioException ? e : error);
        }
        return;
      }
      store.expireSession();
    }
    handler.next(error.copyWith(error: _convert(error)));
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

  // ------------------------------------------------------------- авторизация

  Future<Map<String, dynamic>> register(
    String username,
    String password,
    String name,
  ) async => Map<String, dynamic>.from(
    await _request(
      '/auth/register',
      method: 'POST',
      body: {'username': username, 'password': password, 'name': name},
    ),
  );

  Future<Map<String, dynamic>> login(String username, String password) async =>
      Map<String, dynamic>.from(
        await _request(
          '/auth/login',
          method: 'POST',
          body: {'username': username, 'password': password},
        ),
      );

  Future<Map<String, dynamic>> refreshToken(String refreshToken) async =>
      Map<String, dynamic>.from(
        await _request(
          '/auth/refresh',
          method: 'POST',
          body: {'refresh_token': refreshToken},
        ),
      );

  Future<Map<String, dynamic>> me() async =>
      Map<String, dynamic>.from(await _request('/auth/me'));

  // ---------------------------------------------------------------- каталог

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
        return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } catch (_) {
        _references.remove(type);
        rethrow;
      }
    });
  }

  // ------------------------------------------------------------------ заказы

  Future<List<Map<String, dynamic>>> orders() async {
    final result = await _request('/orders');
    final items = result['items'];
    if (items is! List) {
      throw ApiFailure('Неожиданный формат ответа списка заказов');
    }
    return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> createOrder(
    String customer,
    String product, {
    int days = 7,
  }) async => Map<String, dynamic>.from(
    await _request(
      '/orders',
      method: 'POST',
      body: {'customer': customer, 'product': product, 'days': days},
    ),
  );

  /// Покупатель оформляет заказ на себя: покупатель в теле не передаётся,
  /// сервер подставляет текущего пользователя.
  Future<Map<String, dynamic>> placeOrder(String product, {int days = 7}) async =>
      Map<String, dynamic>.from(
        await _request(
          '/orders',
          method: 'POST',
          body: {'product': product, 'days': days},
        ),
      );

  Future<Map<String, dynamic>> closeOrder(String id) async =>
      Map<String, dynamic>.from(
        await _request('/orders/$id/close', method: 'POST'),
      );

  Future<Map<String, dynamic>> extendOrder(String id, {int days = 7}) async =>
      Map<String, dynamic>.from(
        await _request(
          '/orders/$id/extend',
          method: 'POST',
          body: {'days': days},
        ),
      );

  // ------------------------------------------------------------ пользователи

  Future<List<Map<String, dynamic>>> users() async {
    final result = await _request('/users');
    final items = result['items'];
    if (items is! List) {
      throw ApiFailure('Неожиданный формат ответа списка пользователей');
    }
    return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> updateUser(String id, {String? role, String? name}) async {
    await _request('/users/$id', method: 'PUT', body: {
      'data': {'role': role, 'name': name},
    });
  }

  /// Аккаунты с ролью customer — для оформления заказов менеджером.
  Future<List<Map<String, dynamic>>> customers() async {
    final result = await _request('/users/customers');
    final items = result['items'];
    if (items is! List) {
      throw ApiFailure('Неожиданный формат ответа списка покупателей');
    }
    return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  // -------------------------------------------------------------- статистика

  Future<Map<String, dynamic>> stats() async =>
      Map<String, dynamic>.from(await _request('/stats'));

  void dispose() {
    cancelList();
    _dio.close();
  }
}
