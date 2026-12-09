# Architecture

```mermaid
flowchart LR
  UI[Flutter widgets] --> Providers[Riverpod providers]
  Providers --> Domain[Pure Dart domain services]
  Domain --> Repositories[Repository interfaces]
  Repositories --> Data[Local or Firebase implementations]
  Data --> Firebase[Firebase services]
```

Private features are behind an authentication-aware setup gate. Journal bodies
use a client-side AES-GCM encryption primitive, while Firestore rules protect
owner-only account subcollections.
