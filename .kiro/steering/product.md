# Product Steering — Hudaayah

## What Hudaayah is
A Duolingo-style, **Quran-only** learning app that helps Muslims build a consistent
daily habit of engaging with the Quran through short, interactive lessons.

Core principle (do not violate):
> **Quran Foundation provides the Quran content; Hudaayah provides the learning experience.**

The competitive advantage is the quality of curriculum, exercises, memorization,
spaced repetition, and UX — NOT owning a Quran database.

## Audience
All Muslims who want to make Quran learning a daily habit. Mixed Arabic literacy:
support both meaning-focused learners and memorization-focused learners.

## Current scope (post-MVP, public launch)
The MVP pilot (Al-Fatihah and Al-Baqarah 1-5) is finished and was tested with real
users. Hudaayah is now going public on Google Play with the **full Quran**.
- All 114 surahs are readable and listenable from QF content.
- Lessons for every surah are generated from QF data, **reviewed by a qualified human**,
  and published surah by surah, shortest surahs first. Unreviewed lessons are never shown.
- Learners choose the surah order: **Shortest first** (by word count, Mushaf order as
  tie-break, Al-Fatihah pinned first) or **Mushaf order**. This is one path with two
  views, not multiple learning paths.
- Learners can open any published lesson. There is no lesson locking.
- Three exercise types: `multiple_choice`, `word_order`, `listening_recall`.
- Google + Apple Sign-In. Server-side grading, XP, streak, daily goal.
- Vocabulary spaced-repetition reviews stay active.
- Online-first. No offline sync.
- Tabs: Home, Read (surahs), Learn (lessons and review), Profile.

## Explicitly out of scope for now
Hadith, tafsir, Seerah, Fiqh, Aqeedah, AI tutor, speech/Tajweed scoring, social
features, leaderboards, teacher/classroom, family dashboards, offline downloads,
Juz-based grouping, levels/badges beyond XP+streak.

## Success metric that matters
Day-1 → Day-2 → Day-7 learner return rate. Everything else is secondary.

## Monetization
Free for now. Donations/subscriptions are allowed later under QF terms (no selling or
redistributing QF content or raw API data as data).

## Tone and adab (respect) rules
- Never frame Quran recall failures as "you failed." Use gentle, encouraging language.
- Never display gamification that implies religious superiority between users.
- Never fragment or rearrange ayah text in a way that alters or misrepresents meaning.
- Always visibly credit Quran Foundation.
- Keep original educational content clearly separated from Quran source text and translation.
