# Testing

```powershell
flutter analyze
flutter test
flutter test test/domain test/core test/auth_gate_test.dart test/widget_test.dart
flutter test --coverage
```

The suite covers welcome and protected navigation, mood validation, AES-GCM
round trips and tampering, nonce uniqueness, reflective prompt abstention,
crisis safety, resource catalog, and reminder policy.
