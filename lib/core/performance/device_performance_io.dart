import 'dart:io';

Future<int> getPlatformProcessorCount() async => Platform.numberOfProcessors;
