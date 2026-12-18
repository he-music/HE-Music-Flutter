# HE-Music patch for audio_service 0.18.19

Sources and license are from the audio_service 0.18.19 pub.dev release.
The Android handler channel adds one app-internal method,
`showRestoredPausedNotification`. It posts the existing media notification
for a restored, ready but paused track without starting playback or entering
the foreground. Playback then uses the same notification and media session.
Dart and Darwin plugin sources are unchanged.

When updating audio_service, reapply or replace this patch and verify the
cold-start and subsequent play/pause transitions on Android.
