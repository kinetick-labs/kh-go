import 'package:dsh_app/phone/phone_channel.dart';

/// No phone control module (it never answered).
class NoPhone extends PhoneChannel {
  @override
  Future<PhoneStatus> status() async => const PhoneStatus.notReady();
}
