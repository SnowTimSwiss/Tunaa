import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'core/tuner.dart';
import 'native.dart';
import 'strings.dart';
import 'ui/home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in [('Anybody', 'OFL-Anybody'), ('Noto Sans Symbols', 'OFL-NotoSansSymbols')]) {
      yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString('assets/fonts/$file.txt'));
    }
  });
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final strings = Strings(PlatformDispatcher.instance.locale.languageCode);
  final tuner = Tuner(DeviceNative(), defaultNaming: strings.defaultNaming);
  await tuner.loadSettings();
  runApp(TunaaApp(tuner: tuner, strings: strings));
}

class TunaaApp extends StatelessWidget {
  const TunaaApp({super.key, required this.tuner, required this.strings});
  final Tuner tuner;
  final Strings strings;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Tunaa',
    color: const Color(0xFFFFB52E),
    debugShowCheckedModeBanner: false,
    supportedLocales: [for (final l in Strings.languages) Locale(l)],
    pageRouteBuilder: <T>(settings, builder) =>
        PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
    builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.4, child: child!),
    home: Home(tuner: tuner, strings: strings),
  );
}
