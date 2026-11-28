# MINDSTORM pentru iOS

Aplicație SwiftUI (iOS 17+), aceeași logică și același format de ședință ca versiunea Android; 27 de limbi.

- **Transcriere:** Whisper (whisper.cpp, offline) aproape în direct, la fiecare pauză; recunoașterea Apple pe dispozitiv; sau „înregistrează apoi transcrie".
- **Calitate maximă:** după înregistrare, a doua trecere cu beam search corectează textul provizoriu, fără a atinge notele editate de mână.
- **Export:** Markdown, text, HTML și pachet CartaColibri (zip) prin foaia de partajare.
- **Construire:** `cd ios && xcodegen generate`, apoi `xcodebuild`. CI-ul produce un IPA nesemnat (`mindstorm.ipa`, nesemnat); pentru instalare se re-semnează (AltStore, Sideloadly sau contul tău de dezvoltator).
