import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../logging/app_logger.dart';

Dio createDioClient() {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: AppConfig.requestTimeoutSeconds),
      receiveTimeout: const Duration(seconds: AppConfig.requestTimeoutSeconds),
      sendTimeout: const Duration(seconds: AppConfig.requestTimeoutSeconds),
      responseType: ResponseType.json,
      headers: const {'Accept': '*/*'},
    ),
  );

  if (AppConfig.logNetwork && !AppConfig.isProduction) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          AppLogger.debug('HTTP ${options.method} ${options.uri}');
          handler.next(options);
        },
        onResponse: (response, handler) {
          AppLogger.debug(
            'HTTP ${response.statusCode} ${response.requestOptions.uri}',
          );
          handler.next(response);
        },
        onError: (error, handler) {
          AppLogger.warning(
            'HTTP request failed: ${error.requestOptions.uri}',
            error: error,
          );
          handler.next(error);
        },
      ),
    );
  }
  return dio;
}
