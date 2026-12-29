import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/dio_client.dart';

/// Application-wide dependencies are exposed through providers.
/// Feature repositories and services should be registered here as they are ported.
final dioProvider = Provider<Dio>((ref) => createDioClient());

final appReadinessProvider = Provider<bool>((ref) => true);
