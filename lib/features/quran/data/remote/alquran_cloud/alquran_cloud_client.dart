import 'package:dio/dio.dart';
import 'package:rafiq/core/network/api_result.dart';

class AlQuranCloudClient {
  AlQuranCloudClient(this._dio);

  static const baseUrl = 'https://api.alquran.cloud/v1';
  final Dio _dio;

  factory AlQuranCloudClient.create() {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 40),
        sendTimeout: const Duration(seconds: 20),
        responseType: ResponseType.json,
        headers: const {
          'Accept': 'application/json',
          'Accept-Encoding': 'gzip',
        },
      ),
    );
    return AlQuranCloudClient(dio);
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: query,
      );
      final body = response.data;

      if (body is! Map) {
        throw FormatException(
          'استجابة غير متوقعة من الخادم. نوع البيانات: ${body.runtimeType}',
        );
      }

      final json = Map<String, dynamic>.from(body);
      if (json['code'] != 200 || json['status'] != 'OK') {
        throw ApiFailure(
          'خدمة القرآن أعادت استجابة غير ناجحة: '
          'code=${json['code']}, status=${json['status']}, '
          'message=${json['data']}',
        );
      }
      return json;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final uri = e.requestOptions.uri;
      final responseBody = e.response?.data;

      if (status == 429) {
        throw const NetworkFailure(
          'تم تجاوز حد الطلبات مؤقتًا (HTTP 429). انتظر قليلًا ثم أعد المحاولة.',
        );
      }
      if (status == 404) {
        throw NetworkFailure(
          'الخادم لم يجد المسار المطلوب (HTTP 404).\nالرابط: $uri',
        );
      }
      if (status != null && status >= 500) {
        throw NetworkFailure(
          'خدمة القرآن تواجه مشكلة مؤقتة (HTTP $status). حاول لاحقًا.',
        );
      }
      if (status != null) {
        throw NetworkFailure(
          'فشل طلب السورة (HTTP $status).\n'
          'الرابط: $uri\n'
          'رد الخادم: $responseBody',
        );
      }

      switch (e.type) {
        case DioExceptionType.connectionTimeout:
          throw const NetworkFailure(
            'انتهت مهلة الاتصال بخادم القرآن. تحقق من الشبكة أو جرّب DNS آخر.',
          );
        case DioExceptionType.sendTimeout:
          throw const NetworkFailure('انتهت مهلة إرسال الطلب.');
        case DioExceptionType.receiveTimeout:
          throw const NetworkFailure(
            'الخادم لم يرسل البيانات في الوقت المحدد.',
          );
        case DioExceptionType.transformTimeout:
          throw NetworkFailure(
            'انتهت مهلة معالجة استجابة خادم القرآن.\\n'
            'التفاصيل: ${e.message ?? 'غير متاحة'}',
          );
        case DioExceptionType.connectionError:
          throw NetworkFailure(
            'تعذر إنشاء اتصال بخادم القرآن. '
            'قد تكون المشكلة DNS أو حظرًا من الشبكة.\n'
            'التفاصيل: ${e.message ?? 'غير متاحة'}\n'
            'الرابط: $uri',
          );
        case DioExceptionType.badCertificate:
          throw NetworkFailure(
            'تعذر التحقق من شهادة اتصال HTTPS.\n'
            'التفاصيل: ${e.message ?? 'غير متاحة'}',
          );
        case DioExceptionType.badResponse:
          throw NetworkFailure(
            'الخادم أعاد استجابة غير صالحة.\n'
            'التفاصيل: ${e.message ?? 'غير متاحة'}',
          );
        case DioExceptionType.cancel:
          throw const NetworkFailure('تم إلغاء طلب تحميل السورة.');
        case DioExceptionType.unknown:
          throw NetworkFailure(
            'حدث خطأ أثناء الاتصال بخادم القرآن.\n'
            'النوع: ${e.error.runtimeType}\n'
            'التفاصيل: ${e.message ?? e.error?.toString() ?? 'غير متاحة'}',
          );
      }
    }
  }

  Future<dynamic> data(
    String path, {
    Map<String, dynamic>? query,
  }) async =>
      (await get(path, query: query))['data'];
}
