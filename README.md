# Aether POS

A fully customizable, multi-tenant Point-of-Sale system built with Flutter. Unlike traditional POS software that forces every business into the same rigid template, Aether POS lets store owners shape the app around their own brand and inventory structure — no code required.

## Features

- **White-label branding** — store owners can set their own store name, upload a custom logo, and choose a theme from a 3-color palette picker
- **Custom form builder** — define your own inventory fields on the fly (flavor, size, kg, barcode, or anything specific to your business) instead of being locked into a fixed product schema
- **Multi-tenant architecture** — multiple independent stores run on a single platform, each with isolated data and branding
- **Offline-first** — full functionality without an internet connection, with automatic background sync once reconnected
- **Superadmin dashboard** — manage tenant requests, activation, and activity logs across all stores from a single control panel

## Tech Stack

- **Flutter** / **Dart** — cross-platform app framework
- **BLoC** — state management
- **Isar** — local on-device database for offline-first storage
- **Supabase** — cloud backend for sync, auth, and multi-tenant data
- **Gmail-based one-time codes** — lightweight activation/unlock flow without a full auth provider

## How It Works

Each tenant (store) gets its own isolated configuration — branding, theme, and inventory schema are stored locally via Isar and synced to Supabase using a dirty-flag pattern, so the app stays fully usable offline and catches up automatically when connectivity returns.

The form builder is the core of the customization system: rather than hardcoding fields like "size" or "flavor," store owners define their own product attributes through a shared field-configuration system, which then drives how products are added, edited, and displayed throughout the app.

## Status

Actively in development.

## Getting Started

This is a Flutter project. To run it locally:

```bash
flutter pub get
flutter run
```

For general Flutter setup, see the [official documentation](https://docs.flutter.dev/).
