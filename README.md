# Eloko pour iOS

Plugin iOS au-dessus du [SDK Swift](https://github.com/pmfix-ai/sdk-swift-flagfix). Il ne parle pas un autre contrat HTTP. Il branche le client sur l’appareil.

- file et identité dans `Application Support/eloko/eloko-session.json`
- `NWPathMonitor` : pas d’envoi tant que le chemin réseau n’est pas disponible, flush au retour
- `UIApplication.didEnterBackgroundNotification` : flush immédiat
- `UIApplication.willEnterForegroundNotification` : rechargement des flags, puis flush

iOS 13+. Swift 5.9+. Produit SPM `ElokoIOS`.

La clé attendue est une clé **client**. L’évaluation passe par `POST /api/v1/runtime/evaluate-public`.

## Installer

Le plugin dépend du dépôt Swift. Ajouter les deux paquets, ou seulement celui-ci (il tire `Eloko` depuis `sdk-swift-eloko`, branche `main`).

```
https://github.com/pmfix-ai/sdk-ios-flagfix.git
```

```swift
.package(url: "https://github.com/pmfix-ai/sdk-ios-flagfix.git", branch: "main")
```

Produit à lier : `ElokoIOS`.

## Démarrage

```swift
import ElokoIOS

let session = ElokoIOSSession(
    clientKey: "ff_development_client-sdk.xxxx",
    apiHost: "https://api.eloko.app",
    defaultFlags: ["beta_banner": false]
)
try session.start()
try session.client.identify("user_123", traits: ["plan": "pro"])
session.client.track("checkout_started", properties: ["productId": "p1"])
```

`session.client` est un `ElokoClient` en mode `client`. Flags, expériences et analytics ont la même surface que le SDK Swift : `hasFeature` n’expose pas, `getExperimentFlag` envoie `$exposure` une fois si le sujet est dans l’expérience.

`session.stop()` retire les observateurs et appelle `shutdown()` (flush, puis arrêt).

## Réseau et threads

`start`, `identify`, `refreshFlags` et `flush` bloquent sur `URLSession`. Les notifications UIKit arrivent sur la file principale. Pour un lot important, déplacer `flush` sur une file de fond plutôt que de laisser le plugin l’appeler sur `main`.

Hors ligne, la file reste dans le fichier. Au retour du chemin réseau, `setOnline(true)` relance l’envoi.

## Dossier personnalisé

```swift
let session = ElokoIOSSession(
    clientKey: clientKey,
    apiHost: "https://api.eloko.app",
    directory: customFolder
)
```

Sans `directory`, le dossier est `Application Support/eloko`.

## Ce que le plugin ajoute, et ce qu’il ne fait pas

Il ajoute le disque, la connectivité et le cycle de vie. Il ne calcule pas les flags en local et n’ouvre pas de flux SSE. Le snapshot de flags n’est pas écrit sur disque : seul l’identité et la file d’événements le sont. Au prochain `start`, les flags sont rechargés depuis la gateway.

Le client Swift nu, sans ce plugin, reste utilisable sur macOS, tvOS et watchOS. Voir [sdk-swift-eloko](https://github.com/pmfix-ai/sdk-swift-flagfix).

## Questionnaires in-app

```swift
let session = ElokoIOSSession(clientKey: "…", apiHost: "https://api.eloko.app", surveys: true, locale: "fr")
DispatchQueue.global().async { try? session.start() }   // bloquant

// SwiftUI, une fois à la racine :
let surveyModel = ElokoSurveyModel(surveys: session.surveys!, locale: "fr")
ContentView()
    .elokoSurveys(surveyModel)

// Sur chaque écran ciblé par les motifs « pages » de la diffusion :
CheckoutView().elokoScreen("Checkout", surveys: session.surveys!)
```

- `ElokoSurveyView` : une question par étape, consentement à la fin si la campagne le demande, fr / en / ar (RTL). Compatible iOS 13.
- Rendu maison (UIKit) : `session.surveys?.onSurvey { prompt in … }`, sans `ElokoSurveyModel`.
- Les questionnaires sont rechargés à chaque retour au premier plan.
- Nécessite la version du SDK Swift qui contient `ElokoSurveys`.
