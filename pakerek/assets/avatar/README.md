# Model sylwetki Pakerka

Pliki `pakerek-athlete.glb` i `pakerek-athlete-female.glb` są samodzielnymi modelami glTF 2.0. Po otwarciu postać stoi w pozie A. Scena jest zapisana w metrach, osią pionową jest Y, a przód postaci wskazuje dodatnią oś Z. Szkielet ma 53 stawy. Klip `Squat` trwa 2,4 sekundy i zawiera pełne powtórzenie z powrotem do pozy bazowej.

## Sterowanie kształtem

Wagi kształtów siatki `Athlete` przyjmują wartości od 0 do 1. Zero odpowiada bazowej sylwetce. Wszystkie części siatki ciała korzystają z tej samej kolejności kształtów. Zmiany kształtu są nakładane przed animacją kości. Nazwy kształtów znajdują się w polu glTF `meshes[].extras.targetNames`.

| Obszar | Kształty |
|---|---|
| Barki, klatka, plecy | `Muscle_Deltoids`, `Muscle_Pectorals`, `Muscle_Lats` |
| Ramiona | `Muscle_Biceps`, `Muscle_Triceps` |
| Nogi | `Muscle_Quadriceps`, `Muscle_Calves` |
| Brzuch | `Fat_Abdomen_Visceral` wysuwa przednią ścianę brzucha. `Fat_Abdomen_Subcutaneous` zwiększa grubość wokół talii. |
| Klatka, uda, biodra | `Fat_Chest`, `Fat_Thighs`, `Fat_Hips` |
| Pozostałe strefy | `Fat_BackFlanks`, `Fat_Glutes`, `Fat_Arms`, `Fat_Calves`, `Fat_NeckFace` |
| Sylwetka | `Weight_Thin`, `Fat_Overall`, `Build_Light`, `Build_Athletic` |

## API

```js
const model = await PakerekAvatarModel.create(canvas)
await model.applyBodyParams({
  gender: 'female', heightCm: 168, bodyFatPct: 23, muscleMassFactor: 0.65,
  zones: {Muscle_Deltoids: 0.3}, appearance: {outfit: 'assessment', skinHex: '#bd805f'}
})
model.setView({angle: 90, tilt: 0, zoom: 1})
model.setPose(0.5)
```

`PakerekBodyParams.applyBodyParams(patch, previous)` działa bez DOM i zwraca nowy stan. Pominięte pola zachowują poprzednie wartości. Zmiana wariantu bez podania BF zachowuje względne położenie między punktami odniesienia. Skończone liczby są ograniczane do zakresu. Błędne klucze, typy i kolory powodują TypeError.

| Pole | Zakres i znaczenie |
|---|---|
| `gender` | `male` lub `female` |
| `heightCm` | 140–215 cm, jednolita skala ciała i szkieletu |
| `bodyFatPct` | minimum / baza / maksimum wynoszą 7 / 19 / 45 dla M i 14 / 27 / 50 dla K |
| `muscleMassFactor` | 0–1, baza 0,5 |
| `zones` | 17 stref z tabeli, każda 0–1. Przy wysokim BF wpływ stref maleje. Cztery kształty globalne wylicza `morphWeights`. |
| `appearance` | `skinHex`, `hairHex`, `browHex`, `eyeHex`, `topHex`, `shortsHex`, `shoesHex` w formacie #RRGGBB. `outfit` przyjmuje `training` lub `assessment`. |

`setPose` przyjmuje głębokość przysiadu 0–1. Po zamknięciu podglądu wywołaj `model.dispose()`. Pobierany GLB zawiera bazową postać z kompletem deformacji. Ustawienia suwaków pozostają w przeglądarce.

Parametry opisują wizualny rozkład objętości. Powiązanie ich z pomiarem składu ciała wymaga osobnej kalibracji.

## Siatka i materiały

Postać ma gładkie normalne, rozłożone UV i maksymalnie cztery wagi kości na wierzchołek. Dopasowana koszulka oraz spodenki współdzielą powierzchnię deformacji z ciałem. Brzegi materiałów poruszają się razem także podczas zgięcia stawów. Każdy materiał odzieży ma neutralną teksturę i własny kolor bazowy PBR. Kolor koszulki, spodenek, lamówek lub obuwia można zmienić przez `pbrMetallicRoughness.baseColorFactor`.

## Źródła i odtworzenie

Siatka HM08, szkielet Game Engine, bazowe wagi, część kształtów anatomicznych, włosy, brwi, oczy, tekstura skóry i obuwie pochodzą z zasobów MakeHuman Community udostępnionych na CC0. Generator dopasowuje pozę, tworzy strój, rozdziela strefy deformacji, dostosowuje wagi zgięć i dodaje animację. [MPFB](https://github.com/makehumancommunity/mpfb2/tree/d9648f3257a0b9712281d466245f30d656250154) · [MakeHuman](https://github.com/makehumancommunity/makehuman/tree/a8bc2d54ff0ac92e78ff71431b1023eda42bf482) · [Zasoby systemowe](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) · [CC0](https://creativecommons.org/publicdomain/zero/1.0/)

Generator korzysta z Pythona, NumPy, SciPy i Pillow. Uruchomiony z katalogu Pakerka zapisuje GLB oraz skompresowaną kopię do otwierania aplikacji bezpośrednio z dysku. Przy pierwszym generowaniu pobiera dane źródłowe do wskazanego katalogu. Test geometrii wymaga dodatkowo PyMeshLab.

```powershell
py tools/build_avatar.py --cache "$env:TEMP/pakerek-avatar-sources"
py tools/check_avatar.py
```

Podgląd ładuje lokalny pakiet Three.js 0.158.0 z GLTFLoader i dekoderem gzip fflate 0.6.9. [Three.js](https://github.com/mrdoob/three.js/tree/r158) · [Licencja Three.js](LICENSE-three.txt) · [Licencja fflate](LICENSE-fflate.txt)
