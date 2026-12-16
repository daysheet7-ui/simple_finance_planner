enum ApkInstallLaunchStatus {
  launched,
  needsPermission,
}

bool get isInAppApkInstallSupported => false;

Future<String?> getPreferredAndroidAbi() async => null;

Future<String> downloadApkToCache({
  required String url,
  required void Function(int receivedBytes, int totalBytes) onProgress,
  required bool Function() isCancelled,
}) async {
  throw UnsupportedError('Instalasi APK langsung hanya tersedia di Android.');
}

bool isDownloadCancelledError(Object error) => false;

Future<ApkInstallLaunchStatus> triggerNativeApkInstall(String apkPath) async {
  throw UnsupportedError('Instalasi APK langsung hanya tersedia di Android.');
}

Future<void> openAndroidInstallPermissionSettings() async {}
