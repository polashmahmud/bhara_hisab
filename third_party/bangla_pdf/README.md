# bangla_pdf 1.9.2, with one change

A copy of [bangla_pdf](https://pub.dev/packages/bangla_pdf) (see `LICENSE` and
`LICENSE-FONTS.txt`).

`lib/src/shaping/bengali_shaper.dart` read a debugging switch from
`Platform.environment`, which throws in a browser, so no PDF could be made on
the web. The copy reads it with `bool.fromEnvironment` instead.

Delete this folder and its `dependency_overrides` entry in `pubspec.yaml` once a
release of the package has this fixed.
