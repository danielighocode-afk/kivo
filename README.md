# KIVO Business (stage 3: connected to Supabase)

Stage 4 adds the redesign, animations and a Mapbox route map.

## Before first run

1. Run `supabase/schema.sql` once in the Supabase SQL Editor (done).
2. For testing, turn off "Confirm email": Authentication > Sign In / Providers > Email.

## Run it

Open this folder in a terminal, then:

    flutter create . --platforms=android,ios
    flutter pub get
    flutter run

`flutter create .` adds the Android and iOS folders. Delete `test/widget_test.dart` if it appears.

Before building a release for Android, add this line to
`android/app/src/main/AndroidManifest.xml`, above `<application`:

    <uses-permission android:name="android.permission.INTERNET"/>

## Not built yet

Maps, live tracking, tracking links, chat, in-app calls, push notifications and
independent riders.
