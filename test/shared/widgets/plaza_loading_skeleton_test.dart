import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/shared/widgets/animated_skeleton.dart';
import 'package:he_music_flutter/shared/widgets/plaza_loading_skeleton.dart';

void main() {
  group('SectionTitleSkeleton', () {
    testWidgets('应渲染 SkeletonBox', (tester) async {
      await tester.pumpWidget(_wrap(const SectionTitleSkeleton(width: 100)));

      expect(find.byType(SkeletonBox), findsOneWidget);
    });
  });

  group('PlazaPlatformTabsSkeleton', () {
    testWidgets('应渲染 4 个 SkeletonBox', (tester) async {
      await tester.pumpWidget(
        _wrap(const SizedBox(height: 50, child: PlazaPlatformTabsSkeleton())),
      );

      expect(find.byType(SkeletonBox), findsNWidgets(4));
    });

    testWidgets('宽屏下应与容器左侧对齐', (tester) async {
      const hostKey = ValueKey<String>('platform-tabs-skeleton-host');
      await tester.pumpWidget(
        _wrap(
          const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              key: hostKey,
              width: 600,
              child: Column(children: <Widget>[PlazaPlatformTabsSkeleton()]),
            ),
          ),
        ),
      );

      final hostLeft = tester.getTopLeft(find.byKey(hostKey)).dx;
      final firstItemLeft = tester
          .getTopLeft(find.byType(SkeletonBox).first)
          .dx;
      expect(firstItemLeft, hostLeft);
    });
  });

  group('UnderlineTabsSkeleton', () {
    testWidgets('应按配置渲染标签骨架且窄屏不溢出', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 240,
            child: UnderlineTabsSkeleton(itemWidths: <double>[48, 64, 52, 60]),
          ),
        ),
      );

      expect(find.byType(SkeletonBox), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    });
  });

  group('PlazaFilterPanelSkeleton', () {
    testWidgets('默认应渲染 2 行', (tester) async {
      await tester.pumpWidget(
        _wrap(const SizedBox(height: 200, child: PlazaFilterPanelSkeleton())),
      );

      // 每行 4 个 SkeletonBox
      expect(find.byType(SkeletonBox), findsNWidgets(8));
    });

    testWidgets('trailingButton 为 true 时每行多一个按钮', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            height: 200,
            child: PlazaFilterPanelSkeleton(trailingButton: true),
          ),
        ),
      );

      // 2 行 × (4 chip + 1 button) = 10
      expect(find.byType(SkeletonBox), findsNWidgets(10));
    });

    testWidgets('rowCount 可自定义', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            height: 300,
            child: PlazaFilterPanelSkeleton(rowCount: 3),
          ),
        ),
      );

      // 3 行 × 4 = 12
      expect(find.byType(SkeletonBox), findsNWidgets(12));
    });
  });

  group('GridCardSkeleton', () {
    testWidgets('应渲染 3 个 SkeletonBox', (tester) async {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: SizedBox(width: 200, height: 300, child: GridCardSkeleton()),
          ),
        ),
      );

      expect(find.byType(SkeletonBox), findsNWidgets(3));
    });

    testWidgets('高度接近实际电台 grid 单元格时不应溢出', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 164.8,
            height: 196.2,
            child: GridCardSkeleton(),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('PlazaGridSkeleton', () {
    testWidgets('应渲染 GridView', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 400,
            height: 400,
            child: PlazaGridSkeleton(itemCount: 4),
          ),
        ),
      );

      expect(find.byType(GridView), findsOneWidget);
    });
  });

  group('PlazaArtistListSkeleton', () {
    testWidgets('普通主题下不绘制 item 背景', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 400,
            height: 120,
            child: PlazaArtistListSkeleton(itemCount: 1),
          ),
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blue,
            ).copyWith(surface: Colors.red),
          ),
        ),
      );

      final backgrounds = find.descendant(
        of: find.byType(PlazaArtistListSkeleton),
        matching: find.byWidgetPredicate((widget) {
          final decoration = widget is Container ? widget.decoration : null;
          return decoration is BoxDecoration && decoration.color == Colors.red;
        }),
      );
      expect(backgrounds, findsNothing);
    });
  });

  group('PlazaVideoGridSkeleton', () {
    testWidgets('应渲染 GridView', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 400,
            height: 400,
            child: PlazaVideoGridSkeleton(itemCount: 4),
          ),
        ),
      );

      expect(find.byType(GridView), findsOneWidget);
    });
  });

  group('VideoGridCardSkeleton', () {
    testWidgets('应渲染 5 个 SkeletonBox', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 180,
            height: 150,
            child: VideoGridCardSkeleton(),
          ),
        ),
      );

      // 封面 1 + 覆盖角标 2 + 标题/作者 2 = 5
      expect(find.byType(SkeletonBox), findsNWidgets(5));
    });
  });

  group('VideoCardSkeleton', () {
    testWidgets('应渲染 6 个 SkeletonBox', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(width: 400, height: 120, child: VideoCardSkeleton()),
        ),
      );

      // 封面 1 + 时长覆盖 2 + 文字 3 = 6
      expect(find.byType(SkeletonBox), findsNWidgets(6));
    });

    testWidgets('普通主题下不绘制 item 背景', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(width: 400, height: 120, child: VideoCardSkeleton()),
        ),
      );

      final theme = Theme.of(tester.element(find.byType(VideoCardSkeleton)));
      final background = find.descendant(
        of: find.byType(VideoCardSkeleton),
        matching: find.byWidgetPredicate((widget) {
          final decoration = widget is Container ? widget.decoration : null;
          return decoration is BoxDecoration &&
              decoration.color ==
                  theme.colorScheme.surface.withValues(alpha: 0.76);
        }),
      );
      expect(background, findsNothing);
    });
  });

  group('KeywordWrapSkeleton', () {
    testWidgets('默认应渲染 6 个 SkeletonBox', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(width: 400, height: 100, child: KeywordWrapSkeleton()),
        ),
      );

      expect(find.byType(SkeletonBox), findsNWidgets(6));
    });
  });

  group('RankingGroupsSkeleton', () {
    testWidgets('普通主题下不绘制 item 背景', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 400,
            height: 600,
            child: RankingGroupsSkeleton(),
          ),
          theme: ThemeData(cardTheme: const CardThemeData(color: Colors.red)),
        ),
      );

      final backgrounds = find.descendant(
        of: find.byType(RankingGroupsSkeleton),
        matching: find.byWidgetPredicate((widget) {
          final decoration = widget is Container ? widget.decoration : null;
          return decoration is BoxDecoration && decoration.color == Colors.red;
        }),
      );
      expect(backgrounds, findsNothing);
    });
  });

  group('HotKeywordListSkeleton', () {
    testWidgets('默认应渲染 8 行', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 400,
            height: 600,
            child: HotKeywordListSkeleton(),
          ),
        ),
      );

      // 每行 2 个 SkeletonBox（序号 + 关键词）
      expect(find.byType(SkeletonBox), findsNWidgets(16));
    });

    testWidgets('itemCount 可自定义', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 400,
            height: 300,
            child: HotKeywordListSkeleton(itemCount: 3),
          ),
        ),
      );

      expect(find.byType(SkeletonBox), findsNWidgets(6));
    });
  });
}

Widget _wrap(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme,
    home: Scaffold(body: child),
  );
}
