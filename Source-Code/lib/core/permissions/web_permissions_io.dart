import 'package:permission_handler/permission_handler.dart';

bool get webPermissionsSupported => false;

String? get lastWebPermissionError => null;

Future<PermissionStatus> webMicrophoneStatus() async => PermissionStatus.denied;

Future<PermissionStatus> webRequestMicrophone() async => PermissionStatus.denied;

Future<PermissionStatus> webLocationStatus() async => PermissionStatus.denied;

Future<PermissionStatus> webRequestLocation() async => PermissionStatus.denied;
