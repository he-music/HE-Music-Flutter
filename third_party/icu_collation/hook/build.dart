import 'package:hooks/hooks.dart';
import 'package:native_toolchain_rust/native_toolchain_rust.dart';

Future<void> main(List<String> args) => build(args, (input, output) async {
  await RustBuilder(
    assetName: 'icu_collation.dart',
    extraCargoBuildArgs: const ['--locked'],
    buildMode: BuildMode.release,
  ).run(input: input, output: output);
});
