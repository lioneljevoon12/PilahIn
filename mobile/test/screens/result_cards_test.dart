import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/packaging_info.dart';
import 'package:pilahin/models/upcycle_idea.dart';
import 'package:pilahin/screens/result_screen.dart';

Widget _host(ClassificationResult result) => ProviderScope(
      child: MaterialApp(
        theme: buildTheme(useGoogleFonts: false),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ResultScreen(result: result, previewBytes: null, onSortAnother: () {}),
          ),
        ),
      ),
    );

ClassificationResult _result({
  WasteCategory category = WasteCategory.anorganik,
  PackagingInfo? packaging,
  List<UpcycleIdea> ideas = const [],
  List<String> tips = const ['Setor ke bank sampah.'],
}) =>
    ClassificationResult(
      itemName: 'Botol plastik PET',
      category: category,
      confidence: ConfidenceLevel.tinggi,
      disposalSteps: const ['Kosongkan isi botol.', 'Bilas dan pipihkan.'],
      recycleTips: tips,
      impactFact: 'Fakta.',
      material: WasteMaterial.pet,
      packaging: packaging,
      upcycleIdeas: ideas,
    );

const _petPackaging = PackagingInfo(resinCode: '1 (PET)');
const _sachet = PackagingInfo(
  isMultilayer: true,
  note: 'Berlapis aluminium foil, tidak bisa didaur ulang.',
);
const _ideas = [
  UpcycleIdea(title: 'Pot tanaman dari botol', steps: ['Potong botol.', 'Isi dengan tanah.']),
  UpcycleIdea(title: 'Tempat pensil', steps: ['Bersihkan botol.', 'Tempel kertas hias.', 'Selesai.']),
];

void main() {
  testWidgets('tanpa packaging dan ide: kedua kartu baru tidak muncul', (tester) async {
    await tester.pumpWidget(_host(_result()));
    expect(find.text('Info Kemasan'), findsNothing);
    expect(find.text('Kreasi dari Bekas'), findsNothing);
    expect(find.text('Cara Membuang'), findsOneWidget);
  });

  testWidgets('kode resin ditampilkan di kartu Info Kemasan', (tester) async {
    await tester.pumpWidget(_host(_result(packaging: _petPackaging)));
    expect(find.text('Info Kemasan'), findsOneWidget);
    expect(find.text('Kode daur ulang'), findsOneWidget);
    expect(find.text('1 (PET)'), findsOneWidget);
    expect(find.textContaining('multilayer'), findsNothing);
  });

  testWidgets('sachet multilayer: penanda dan catatan ditampilkan, tanpa kode resin', (tester) async {
    await tester.pumpWidget(_host(_result(category: WasteCategory.residu, packaging: _sachet)));
    expect(find.text('Info Kemasan'), findsOneWidget);
    expect(find.textContaining('multilayer'), findsOneWidget);
    expect(find.textContaining('aluminium'), findsOneWidget);
    expect(find.text('Kode daur ulang'), findsNothing);
  });

  testWidgets('ide kreasi ditampilkan lengkap dengan langkah bernomor', (tester) async {
    await tester.pumpWidget(_host(_result(ideas: _ideas)));
    expect(find.text('Kreasi dari Bekas'), findsOneWidget);
    expect(find.text('Pot tanaman dari botol'), findsOneWidget);
    expect(find.text('Tempat pensil'), findsOneWidget);
    expect(find.text('Potong botol.'), findsOneWidget);
    expect(find.text('Tempel kertas hias.'), findsOneWidget);
  });

  testWidgets('urutan kartu: kemasan → cara membuang → kreasi → tips → tahukah kamu', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_result(packaging: _petPackaging, ideas: _ideas)));

    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    final order = [
      top('Info Kemasan'),
      top('Cara Membuang'),
      top('Kreasi dari Bekas'),
      top('Tips Daur Ulang'),
      top('Tahukah Kamu?'),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(order[i], greaterThan(order[i - 1]), reason: 'kartu ke-$i harus di bawah kartu sebelumnya');
    }
    // Kartu utama (nama benda) ada di atas Info Kemasan.
    expect(top('Botol plastik PET'), lessThan(order.first));
  });

  testWidgets('B3 dengan packaging: peringatan tetap paling atas dan tidak ada kreasi', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final json = {
      'item_name': 'Baterai bekas',
      'category': 'b3',
      'confidence': 'tinggi',
      'disposal_steps': ['Bawa ke titik B3.'],
      'recycle_tips': <String>[],
      'impact_fact': 'Fakta.',
      'packaging': {'resin_code': null, 'is_multilayer': false, 'note': 'Kemasan blister.'},
      // Server yang benar tidak mengirim ini; klien tetap harus mengosongkannya.
      'upcycle_ideas': [
        {'title': 'Mainan dari baterai', 'steps': ['a', 'b']},
      ],
    };
    await tester.pumpWidget(_host(ClassificationResult.fromJson(json)));

    expect(find.textContaining('Peringatan Limbah B3'), findsOneWidget);
    expect(find.text('Kreasi dari Bekas'), findsNothing);
    expect(
      tester.getTopLeft(find.textContaining('Peringatan Limbah B3')).dy,
      lessThan(tester.getTopLeft(find.text('Info Kemasan')).dy),
    );
  });
}
