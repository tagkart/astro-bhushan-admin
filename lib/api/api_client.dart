import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/constants.dart';
import '../core/exceptions.dart';

class ApiClient {
  ApiClient._internal();
  static final ApiClient instance = ApiClient._internal();

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  late final Dio _dio = _buildDio();

  Dio get dio => _dio;

  Dio _buildDio() {
    final d = Dio(
      BaseOptions(
        baseUrl: AppConstants.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 60), // 60s for large file uploads
        headers: {'Content-Type': 'application/json'},
      ),
    );

    d.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read(key: AppConstants.keyToken);
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onResponse: (response, handler) {
          handler.next(response);
        },
        onError: (DioException e, handler) {
          if (e.response?.statusCode == 401) {
            handler.reject(
              DioException(
                requestOptions: e.requestOptions,
                error: const UnauthorizedException(),
                type: e.type,
                response: e.response,
              ),
            );
            return;
          }
          if (e.type == DioExceptionType.connectionTimeout ||
              e.type == DioExceptionType.receiveTimeout ||
              e.type == DioExceptionType.connectionError) {
            handler.reject(
              DioException(
                requestOptions: e.requestOptions,
                error: const NetworkException(),
                type: e.type,
              ),
            );
            return;
          }
          handler.next(e);
        },
      ),
    );

    return d;
  }

  /// Parses a DioException into a user-readable [ApiException].
  static ApiException parseError(Object e) {
    if (e is DioException) {
      if (e.error is ApiException) return e.error as ApiException;
      final body = e.response?.data;
      if (body is Map && body['error'] != null) {
        return ApiException(body['error'].toString(),
            statusCode: e.response?.statusCode);
      }
      return ApiException(
        e.message ?? 'An unexpected error occurred.',
        statusCode: e.response?.statusCode,
      );
    }
    if (e is ApiException) return e;
    return ApiException(e.toString());
  }

  /// Performs GET and asserts ok == true.
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final resp = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: queryParameters,
    );
    final data = resp.data!;
    if (data['ok'] == false) {
      throw ApiException(data['error']?.toString() ?? 'Unknown error');
    }
    return data;
  }

  /// Performs POST with JSON body and asserts ok == true.
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final resp = await _dio.post<Map<String, dynamic>>(path, data: body);
    final data = resp.data!;
    if (data['ok'] == false) {
      throw ApiException(data['error']?.toString() ?? 'Unknown error');
    }
    return data;
  }

  /// Performs a multipart POST (file upload) — longer timeout for large files.
  Future<Map<String, dynamic>> postMultipart(
    String path,
    FormData formData,
  ) async {
    final resp = await _dio.post<Map<String, dynamic>>(
      path,
      data: formData,
      options: Options(
        // The boundary must be in the header, or PHP cannot parse the body
        // ($_POST / $_FILES come out empty -> "uid is required").
        contentType: 'multipart/form-data; boundary=${formData.boundary}',
        sendTimeout: const Duration(seconds: 120),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    final data = resp.data!;
    if (data['ok'] == false) {
      throw ApiException(data['error']?.toString() ?? 'Unknown error');
    }
    return data;
  }
}
