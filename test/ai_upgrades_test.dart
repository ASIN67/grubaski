import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:grubasek/models/models.dart';
import 'package:grubasek/providers/ai_meal_provider.dart';
import 'package:grubasek/providers/diary_provider.dart';
import 'package:grubasek/repositories/diary_repository.dart';
import 'package:grubasek/screens/ai_meal_estimation_screen.dart';
import 'package:grubasek/screens/create_custom_product_screen.dart';
import 'package:grubasek/services/ai_meal_service.dart';
import 'package:grubasek/services/hive_service.dart';
import 'package:grubasek/utils/voice_input_helper.dart';
import 'package:grubasek/widgets/ai_macro_finisher_sheet.dart';

class _CapturingMockAdapter implements HttpClientAdapter {
  final Map<String, dynamic> responseData;
  final List<Map<String, dynamic>> capturedBodies = [];

  _CapturingMockAdapter(this.responseData);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.data is String) {
      capturedBodies.add(
        Map<String, dynamic>.from(jsonDecode(options.data as String) as Map),
      );
    }
    return ResponseBody.fromString(
      jsonEncode(responseData),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempDir;
  late DiaryRepository diaryRepo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = await Directory.systemTemp.createTemp('ai_upgrades_test_');
    await HiveService.instance.init(customPath: tempDir.path);
    diaryRepo = DiaryRepository(hiveService: HiveService.instance);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('ScannedNutritionLabel & OCR parsing', () {
    test('parseScannedNutritionLabelJson parses markdown-fenced JSON accurately', () {
      const raw = '''
```json
{
  "name": "Jogurt Skyr naturalny",
  "brand": "Piątnica",
  "caloriesPer100g": 64,
  "proteinPer100g": 12.0,
  "carbsPer100g": 4.1,
  "fatPer100g": 0.2,
  "fiberPer100g": 0.0,
  "servingSizeGrams": 150,
  "servingName": "1 kubeczek"
}
```
''';

      final label = AiMealService.parseScannedNutritionLabelJson(raw);
      expect(label.name, 'Jogurt Skyr naturalny');
      expect(label.brand, 'Piątnica');
      expect(label.caloriesPer100g, 64.0);
      expect(label.proteinPer100g, 12.0);
      expect(label.carbsPer100g, 4.1);
      expect(label.fatPer100g, 0.2);
      expect(label.fiberPer100g, 0.0);
      expect(label.servingSizeGrams, 150.0);
      expect(label.servingName, '1 kubeczek');
    });

    test('ScannedNutritionLabel.fromJson handles comma decimals and fallback keys', () {
      final label = ScannedNutritionLabel.fromJson({
        'productName': 'Serek wiejski',
        'kcal': '97,5',
        'protein': '11,2',
        'carbohydrates': '2,4',
        'fat': '4,5',
        'servingSize': '200',
      });

      expect(label.name, 'Serek wiejski');
      expect(label.brand, isNull);
      expect(label.caloriesPer100g, 97.5);
      expect(label.proteinPer100g, 11.2);
      expect(label.carbsPer100g, 2.4);
      expect(label.fatPer100g, 4.5);
      expect(label.servingSizeGrams, 200.0);
    });

    test('extractNutritionLabelFromImage calls Gemini Vision and parses result', () async {
      final adapter = _CapturingMockAdapter({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode({
                    'name': 'Płatki owsiane górskie',
                    'brand': 'Melvit',
                    'caloriesPer100g': 379,
                    'proteinPer100g': 13.5,
                    'carbsPer100g': 62.0,
                    'fatPer100g': 7.0,
                    'fiberPer100g': 10.0,
                    'servingSizeGrams': 50,
                    'servingName': '5 łyżek',
                  }),
                }
              ],
            },
          }
        ],
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AiMealService(
        dio: dio,
        supabaseClientProvider: () => null,
      );

      final result = await service.extractNutritionLabelFromImage(
        imageBytes: Uint8List.fromList([1, 2, 3, 4]),
      );

      expect(result.name, 'Płatki owsiane górskie');
      expect(result.brand, 'Melvit');
      expect(result.caloriesPer100g, 379.0);
      expect(result.fiberPer100g, 10.0);
      expect(adapter.capturedBodies, hasLength(1));
    });

    test('extractNutritionLabelFromImage rejects empty bytes', () async {
      final service = AiMealService(supabaseClientProvider: () => null);
      expect(
        () => service.extractNutritionLabelFromImage(imageBytes: Uint8List(0)),
        throwsArgumentError,
      );
    });
  });

  group('Fridge Mode prompt generation & provider', () {
    test('buildMacroFinisherPrompt includes fridge instructions only when provided', () {
      final openPrompt = AiMealService.buildMacroFinisherPrompt(
        remainingCalories: 500,
        remainingProtein: 40,
        remainingCarbs: 50,
        remainingFat: 15,
      );
      expect(openPrompt, isNot(contains('TRYB LODÓWKA')));

      final fridgePrompt = AiMealService.buildMacroFinisherPrompt(
        remainingCalories: 500,
        remainingProtein: 40,
        remainingCarbs: 50,
        remainingFat: 15,
        fridgeIngredients: 'twaróg, banan, płatki owsiane',
      );
      expect(fridgePrompt, contains('TRYB LODÓWKA'));
      expect(fridgePrompt, contains('twaróg, banan, płatki owsiane'));
      expect(fridgePrompt, contains('~500 kcal'));
    });

    test('AiMealNotifier.suggestMacroFinisher forwards fridgeIngredients to service', () async {
      final adapter = _CapturingMockAdapter({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode({
                    'suggestions': [
                      {
                        'title': 'Owsianka z twarogiem i bananem',
                        'description': 'Wymieszaj składniki na ciepło.',
                        'prepTimeMinutes': 10,
                        'calories': 440,
                        'protein': 32.0,
                        'carbs': 54.0,
                        'fat': 8.0,
                        'ingredients': [
                          '150g twarogu',
                          '50g płatków owsianych',
                          '1 banan'
                        ],
                      }
                    ],
                  }),
                }
              ],
            },
          }
        ],
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = AiMealService(
        dio: dio,
        supabaseClientProvider: () => null,
      );

      final container = ProviderContainer(
        overrides: [
          aiMealServiceProvider.overrideWithValue(service),
          diaryRepositoryProvider.overrideWithValue(diaryRepo),
        ],
      );
      addTearDown(container.dispose);

      final suggestions = await container
          .read(aiMealProvider.notifier)
          .suggestMacroFinisher(
            remainingCalories: 460,
            remainingProtein: 35,
            remainingCarbs: 50,
            remainingFat: 10,
            fridgeIngredients: 'twaróg, banan, płatki owsiane',
          );

      expect(suggestions, hasLength(1));
      expect(suggestions.first.title, 'Owsianka z twarogiem i bananem');
      final reqBody = (adapter.capturedBodies.single['requestBody'] ??
          adapter.capturedBodies.single) as Map<String, dynamic>;
      final sentText = ((reqBody['contents'] as List)
              .first['parts'] as List)
          .first['text'] as String;
      expect(sentText, contains('twaróg, banan, płatki owsianych'.substring(0, 14)));
      expect(sentText, contains('TRYB LODÓWKA'));
    });
  });

  group('CreateCustomProductScreen AI label scan UI', () {
    testWidgets('renders AI scan button and auto-fills form after scanning label', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final adapter = _CapturingMockAdapter({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode({
                    'name': 'Twaróg chudy',
                    'brand': 'Mlekovita',
                    'caloriesPer100g': 98,
                    'proteinPer100g': 19.5,
                    'carbsPer100g': 3.5,
                    'fatPer100g': 0.5,
                    'fiberPer100g': 0.0,
                    'servingSizeGrams': 250,
                    'servingName': '1 kostka',
                  }),
                }
              ],
            },
          }
        ],
      });
      final service = AiMealService(
        dio: Dio()..httpClientAdapter = adapter,
        supabaseClientProvider: () => null,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: CreateCustomProductScreen(
            aiMealService: service,
            onPickLabelImage: (_) async => Uint8List.fromList([9, 8, 7]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Skanuj etykietę AI'), findsOneWidget);

      await tester.tap(find.text('Skanuj etykietę AI'));
      await tester.pumpAndSettle();

      expect(find.text('Zrób zdjęcie aparatem'), findsOneWidget);
      expect(find.text('Wybierz z galerii'), findsOneWidget);

      await tester.tap(find.text('Wybierz z galerii'));
      await tester.pumpAndSettle();

      expect(find.text('Twaróg chudy'), findsOneWidget);
      expect(find.text('Mlekovita'), findsOneWidget);
      expect(find.text('98'), findsOneWidget);
      expect(find.text('19.5'), findsOneWidget);
      expect(find.text('3.5'), findsOneWidget);
      expect(find.text('0.5'), findsOneWidget);
      expect(find.text('250'), findsOneWidget);
      expect(find.text('1 kostka'), findsOneWidget);
    });

    testWidgets('autoScanLabel opens source picker automatically', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: CreateCustomProductScreen(
            initialBarcode: '5900000000001',
            autoScanLabel: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Zrób zdjęcie aparatem'), findsOneWidget);
      expect(find.text('Wybierz z galerii'), findsOneWidget);
    });
  });

  group('AiMacroFinisherSheet Fridge Mode UI', () {
    testWidgets('renders fridge input, quick chips, and sends selected fridge ingredients', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final adapter = _CapturingMockAdapter({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode({
                    'suggestions': [
                      {
                        'title': 'Omlet twarogowy z bananem',
                        'description': 'Szybki omlet białkowy.',
                        'prepTimeMinutes': 12,
                        'calories': 430,
                        'protein': 34.0,
                        'carbs': 38.0,
                        'fat': 14.0,
                        'ingredients': ['2 jajka', '100g twarogu', '1 banan'],
                      }
                    ],
                  }),
                }
              ],
            },
          }
        ],
      });
      final service = AiMealService(
        dio: Dio()..httpClientAdapter = adapter,
        supabaseClientProvider: () => null,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiMealServiceProvider.overrideWithValue(service),
            diaryRepositoryProvider.overrideWithValue(diaryRepo),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: AiMacroFinisherSheet(
                remainingCalories: 450,
                remainingProtein: 35,
                remainingCarbs: 40,
                remainingFat: 15,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Składniki z lodówki (opcjonalnie)'), findsOneWidget);
      for (final chip in ['Jajka', 'Kurczak', 'Twaróg', 'Skyr', 'Owsianka', 'Banan']) {
        expect(find.widgetWithText(FilterChip, chip), findsOneWidget);
      }

      await tester.tap(find.widgetWithText(FilterChip, 'Jajka'));
      await tester.tap(find.widgetWithText(FilterChip, 'Twaróg'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Szukaj'));
      await tester.pumpAndSettle();

      expect(adapter.capturedBodies, hasLength(2));
      final secondBody = (adapter.capturedBodies.last['requestBody'] ??
          adapter.capturedBodies.last) as Map<String, dynamic>;
      final secondPrompt = ((secondBody['contents'] as List)
              .first['parts'] as List)
          .first['text'] as String;
      expect(secondPrompt, contains('TRYB LODÓWKA'));
      expect(secondPrompt, contains('Jajka, Twaróg'));
    });
  });

  group('AiMealEstimationScreen Voice Input UI', () {
    testWidgets('renders microphone button and handles unsupported platform gracefully', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final service = AiMealService(
        dio: Dio()..httpClientAdapter = _CapturingMockAdapter({}),
        supabaseClientProvider: () => null,
      );

      expect(isVoiceInputSupported, isFalse);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aiMealServiceProvider.overrideWithValue(service),
            diaryRepositoryProvider.overrideWithValue(diaryRepo),
          ],
          child: MaterialApp(
            home: AiMealEstimationScreen(
              initialMealType: MealType.lunch,
              initialDate: DateTime(2026, 12, 1),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final micBtn = find.byTooltip('Dyktuj posiłek głosem');
      expect(micBtn, findsOneWidget);

      await tester.tap(micBtn);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Dyktowanie głosowe w przeglądarce nie jest obsługiwane'),
        findsOneWidget,
      );
    });
  });
}
