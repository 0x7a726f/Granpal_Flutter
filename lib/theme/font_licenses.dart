import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;

/// Where the Inter font licence (SIL Open Font License 1.1) is bundled.
const String interLicenseAsset = 'assets/fonts/inter/OFL.txt';

/// Adds the Inter font licence to the app's licence list (shown by
/// `showLicensePage`), as the Open Font License asks when the font is
/// shipped inside an app. Call once in `main()`.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    final String text = await rootBundle.loadString(interLicenseAsset);
    yield LicenseEntryWithLineBreaks(const <String>['Inter font'], text);
  });
}
