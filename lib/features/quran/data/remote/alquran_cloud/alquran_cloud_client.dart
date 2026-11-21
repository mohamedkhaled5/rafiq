import 'package:dio/dio.dart';
import 'package:rafiq/core/network/api_result.dart';

class AlQuranCloudClient {
  AlQuranCloudClient(this._dio);
  static const baseUrl = 'https://api.alquran.cloud/v1';
  final Dio _dio;

  factory AlQuranCloudClient.create() {
    final dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 15),
      responseType: ResponseType.json,
      headers: const {'Accept': 'application/json', 'Accept-Encoding': 'gzip'},
    ));
    return AlQuranCloudClient(dio);
  }

  Future<Map<String, dynamic>> get(String path,
      {Map<String, dynamic>? query}) async {
    try {
      final response = await _dio.get<dynamic>(path, queryParameters: query);
      final body = response.data;
      if (body is! Map) throw const FormatException('Unexpected API response');
      final json = Map<String, dynamic>.from(body);
      if (json['code'] != 200 || json['status'] != 'OK') {
        throw ApiFailure('${json['status'] ?? 'API error'}');
      }
      return json;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 429) throw const NetworkFailure('تم تجاوز حد الطلبات مؤقتًا. حاول لاحقًا.');
      if (status != null && status >= 500) {
        throw const NetworkFailure('خدمة القرآن غير متاحة مؤقتًا.');
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.connectionError) {
        throw const NetworkFailure('تعذر الاتصال بالإنترنت.');
      }
      throw NetworkFailure(e.message ?? 'Network request failed');
    }
  }

  Future<dynamic> data(String path, {Map<String, dynamic>? query}) async =>
      (await get(path, query: query))['data'];
}
