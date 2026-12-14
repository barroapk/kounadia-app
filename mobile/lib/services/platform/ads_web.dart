/// Version navigateur : pas de publicité, tout est visible.
class Ads {
  static bool get enabled => false;
  static bool? consent = true;
  static Future<void> init() async {}
  static Future<void> setConsent(bool v) async {}
  static Future<int> rewarded() async => 1;
  static Future<void> gate() async {}
}
