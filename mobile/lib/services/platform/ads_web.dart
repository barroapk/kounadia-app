/// Version navigateur : pas de publicité, tout est visible.
class Ads {
  static bool get enabled => false;
  static Future<bool> rewarded() async => true;
  static Future<void> gate() async {}
}
