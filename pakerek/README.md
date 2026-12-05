# Pakerek

Lokalny prototyp dziennika treningowego. Otwórz `index.html` w przeglądarce lub uruchom podgląd HTTP w katalogu Pakerka poleceniem `py -m http.server 8080 --bind 127.0.0.1` i wejdź na `http://127.0.0.1:8080/`. Zapis planów i sesji jest przypisany do adresu otwartego w przeglądarce.

- Atlas, plany, trening i postępy działają bez zewnętrznych serwisów.
- Atlas zawiera 1 357 ćwiczeń z polskimi nazwami i instrukcjami, listą angażowanych mięśni i sprzętu. Wyniki są podzielone na strony. Filtr „Klipy w aplikacji” pokazuje 1 297 ćwiczeń z lokalnym odtwarzaczem.
- Wyszukiwarka atlasu i edytora planu działa po nazwie ćwiczenia, partii lub sprzęcie. W atlasie można też filtrować ulubione.
- Plan można powielić z poziomu listy. W trwającej sesji Pakerek pozwala zmienić ćwiczenie dla pozostałych serii.
- Zapisane serie można poprawiać w trakcie treningu i w historii. Po korekcie postępy przeliczają się z zapisanych wyników.
- Ekran „Dopasuj trening” używa lokalnych reguł doboru sprzętu i budżetu czasu.
- Na ekranie „Postępy” wykres pokazuje wyniki tego samego ćwiczenia. Do oszacowania 1RM używa serii od 2 do 10 powtórzeń, a przy jednym powtórzeniu pokazuje zapisany ciężar.

## Awatar

W zakładce **Postępy → Awatar** można obracać sylwetkę o 360°, zmieniać objętość siedmiu grup mięśni i dziesięciu obszarów tkanki tłuszczowej oraz obejrzeć przysiad z wybranego kąta. Suwaki sterują wyglądem modelu. Plik do pobrania zawiera szkielet, animację, mapowanie UV, materiały i wszystkie deformacje. [Model GLB](assets/avatar/pakerek-athlete.glb) · [Parametry i źródła modelu](assets/avatar/README.md)

## Rangi

Zakładka „Rangi” zawiera mapę 15 partii, najwyższą i średnią rangę oraz listę wyników ćwiczeń. Mapa pokazuje też serie z ostatnich siedmiu dni, ważone udziałem mięśnia w ćwiczeniu. Kliknięcie obszaru otwiera jego szczegóły. Nazwy wszystkich 24 dywizji są po angielsku.

Domyślny przykład można przełączyć na własne dane. Masa ciała jest zapisywana lokalnie w profilu, a po jego uzupełnieniu także przy nowych seriach. Dla wcześniejszych wpisów rangi używają bieżącej masy profilu. Profil siły obsługuje kg i funty. Dla podciągania i pompek na poręczach można zapisać dodatkowe obciążenie w serii.

Rankingi używają (e1RM = obciążenie × (1 + min(powtórzenia, 12)/30)). W podciąganiu i pompkach na poręczach obciążenie obejmuje masę ciała i dołożony ciężar. Wynik jest dzielony przez masę ciała, a profil żeński stosuje mnożnik 1,35. Progi i mnożnik są ustawieniami punktacji w Pakerku. Przykład działa na osobnych danych.

- `ranking.js` zawiera obliczenia, konfigurację progów ćwiczeń i dane przykładowe.
- `muscle-map.js` i `muscle-map.css` zawierają wektorowe mapy sylwetki i obsługę stanów graficznych.
- `rank-views.js` i `rank-style.css` zawierają ekrany rang, filtr ćwiczeń i szczegóły partii.
- `app.js` łączy ekrany z zapisanym profilem i seriami.

Testy logiki można uruchomić poleceniem `node --test`.

Atlas ładuje podstawowe klipy MP4 i miniatury WebP z `assets/technique`. Karty oznaczone polem `repdbDemo` korzystają z klipów i miniatur w `assets/repdb`.

Próbki do oceny w lokalnym prototypie pochodzą z [RepDB](https://repdb.co/exercise-animations/#preview-download). Warunki użycia niekomercyjnego i oznaczenia źródła są w [licencji paczki](assets/repdb/LICENSE.md).

`catalog-expansion.js` ładuje dodatkowe opisy i instrukcje techniki offline. Dane tekstowe zaadaptowano z [Exercises Dataset](https://github.com/hasaneyldrm/exercises-dataset/tree/7455efae41b330c265e7cd4b78dfa848e7ce5ebd) na warunkach [MIT](assets/atlas/LICENSE-exercises-dataset.txt).

Klipy w `assets/animation` odtwarzają ilustracje zapisane w projekcie. Pochodzą z [Flow Exercise Dataset](https://github.com/ozansozuozgit/flow-exercise-dataset/tree/961bb2739015da373daa43b960c28ee839fe93e6) i [Open Exercise Illustrations](https://github.com/hitmanrepo/open-exercise-illustrations/tree/2786aefa4b36a08faeca8114e0d1eb0af3ef6732). Pliki [licencji Flow](assets/animation/LICENSE-flow.txt), [informacji o pochodzeniu](assets/animation/NOTICE-flow.md) i [licencji Open Exercise Illustrations](assets/animation/LICENSE-open-exercise.txt) są obok klipów. Pętle pokazują kolejne fazy ruchu. Dla 60 ćwiczeń atlas pokazuje instrukcje, a tam, gdzie jest dostępna, także ilustrację pozycji.

Ilustracje w `assets/atlas` są przeznaczone do użycia w aplikacji na warunkach [RepDB Free Tier](assets/atlas/LICENSE-repdb.md). [Exercise data by RepDB (repdb.co)](https://repdb.co/).

Nagrania referencyjne w `assets/media` pochodzą z [Workout Free Videos v2.0.0](https://github.com/namnq/workout-free-videos/tree/v2.0.0) (CC0). Licencje krojów pisma są w katalogu `assets/fonts`.
