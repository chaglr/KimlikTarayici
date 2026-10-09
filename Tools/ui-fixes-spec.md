# UI fixes found in the running app (Turkish locale, 1440 px window)
1. Onboarding "Back" button shows "Arka yüz" (it reuses the card back-side key "Back"). Give navigation its own key (e.g. "Previous" / Turkish "Geri") in all 8 languages; audit other generic keys reused across meanings (Back, Done, Next, Front).
2. Onboarding Apple Intelligence page: Turkish text writes "Apple intelligence"; brand name must be exactly "Apple Intelligence" in every language. Check all languages.
3. Top bar Intelligence pill is truncated ("Zeka…"). It must never truncate: use the brand "Apple Intelligence" untranslated where it fits, otherwise icon-only with tooltip/VoiceOver label (ViewThatFits). Also the scanner chip truncates "HP…zır": show the device short name and status dot without mid-truncation (status via dot + tooltip).
4. Right inspector "A4 sayfa" empty placeholder is too narrow: "Henüz taranmadı" wraps one letter per line. Keep A4 aspect but give it a sensible min width, use lineLimit/minimumScaleFactor, or hide the text when narrow.
Run Tools/verify.sh.
