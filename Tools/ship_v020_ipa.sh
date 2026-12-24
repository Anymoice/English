#!/bin/bash
set -euo pipefail

cd "$HOME/English"
rm -f EnglishApp/Views/WorkspaceRootView.swift EnglishApp/Views/ImmersiveArticleReaderView.swift EnglishApp/Views/FlashcardReviewView.swift EnglishApp/Views/AttemptHistoryView.swift
git add .
git commit -m "feat: ship English v0.2.0 4-tab architecture (Vocab, Question Bank, Grammar, Profile) & build IPA" || true
git tag -f v0.2.0
git push origin main --tags
echo "[OK] Pushed v0.2.0 -> GitHub Actions is now building English.ipa at https://github.com/Anymoice/English/releases/tag/v0.2.0"
