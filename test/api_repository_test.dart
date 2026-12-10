import 'dart:typed_data';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:e_library/repositories/api_repository.dart';

class FakeAdapter implements HttpClientAdapter {
  int calls = 0;
  final Future<ResponseBody> Function(RequestOptions, int) respond;
  FakeAdapter(this.respond);
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) {
    return respond(options, ++calls);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody response(int status, Map<String, dynamic> body) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

ResponseBody raw(int status, String payload, String type) =>
    ResponseBody.fromString(
      payload,
      status,
      headers: {
        Headers.contentTypeHeader: [type],
      },
    );

void main() {
  ApiRepository setup(FakeAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api'));
    dio.httpClientAdapter = adapter;
    return ApiRepository(dio: dio);
  }

  test('list decodes page', () async {
    final repo = setup(
      FakeAdapter(
        (o, n) async =>
            response(200, {'items': [], 'total': 0, 'page': 1, 'size': 10}),
      ),
    );
    expect((await repo.list('products', {}))['total'], 0);
    repo.dispose();
  });
  test('422 exposes field errors', () async {
    final repo = setup(
      FakeAdapter(
        (o, n) async => response(422, {
          'message': 'Validation',
          'errors': {
            'sku': ['Duplicate'],
          },
        }),
      ),
    );
    await expectLater(
      repo.save('products', null, {}),
      throwsA(
        isA<ApiFailure>().having((e) => e.fields['sku'], 'sku', 'Duplicate'),
      ),
    );
    repo.dispose();
  });
  test('unavailable server retries reads exactly three times', () async {
    final adapter = FakeAdapter(
      (o, n) async => throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      ),
    );
    final repo = setup(adapter);
    await expectLater(repo.list('products', {}), throwsA(isA<ApiFailure>()));
    expect(adapter.calls, 3);
    repo.dispose();
  });
  test('creation is never retried', () async {
    final adapter = FakeAdapter(
      (o, n) async => throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      ),
    );
    final repo = setup(adapter);
    await expectLater(
      repo.save('products', null, {}),
      throwsA(isA<ApiFailure>()),
    );
    expect(adapter.calls, 1);
    repo.dispose();
  });
  test('409 preserves conflict message', () async {
    final repo = setup(
      FakeAdapter((o, n) async => response(409, {'message': 'Нет в наличии'})),
    );
    await expectLater(
      repo.sell('1'),
      throwsA(isA<ApiFailure>().having((e) => e.status, 'status', 409)),
    );
    repo.dispose();
  });
  test('html вместо JSON даёт понятную ошибку, а не пустой список', () async {
    final repo = setup(
      FakeAdapter(
        (o, n) async => raw(200, '<!DOCTYPE html><html></html>', 'text/html'),
      ),
    );
    await expectLater(
      repo.list('products', {}),
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.message,
          'message',
          contains('не JSON'),
        ),
      ),
    );
    repo.dispose();
  });
  test('reference requests are cached', () async {
    final adapter = FakeAdapter((o, n) async => response(200, {'items': []}));
    final repo = setup(adapter);
    await repo.references('brands');
    await repo.references('brands');
    expect(adapter.calls, 1);
    repo.dispose();
  });
  test('new search cancels old request', () async {
    final adapter = FakeAdapter((o, n) async {
      await Future<void>.delayed(Duration(milliseconds: n == 1 ? 80 : 1));
      return response(200, {'items': [], 'total': n});
    });
    final repo = setup(adapter);
    final old = repo.list('products', {'search': 's'});
    final check = expectLater(
      old,
      throwsA(isA<ApiFailure>().having((e) => e.cancelled, 'cancelled', true)),
    );
    await repo.list('products', {'search': 'street'});
    await check;
    repo.dispose();
  });
}
