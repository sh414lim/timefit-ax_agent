# Authenticated external chat acceptance

This composition connects the existing ChatScreen, session coordinator, Drift
repository, Outbox worker and production HTTPS/WSS adapter. The default app and
production bootstrap guard remain in effect. Authentication can be enabled in
the dev debug app or in a dedicated staging build, including staging Release.
Both require an explicit build opt-in.

Provide an untracked JSON file with `TIMEFIT_AX_AUTHENTICATED_CHAT=true`,
`TIMEFIT_SUPABASE_URL`, `TIMEFIT_SUPABASE_PUBLISHABLE_KEY` and
`TIMEFIT_AX_CHAT_ORIGIN`. Only the project's modern publishable key belongs in
this file. Server secrets, tokens and passwords never belong in Dart defines.

```sh
flutter run --debug --flavor dev --target lib/main.dart \
  --dart-define-from-file=<private-client-config.json> --device-id=<owned-simulator>
```

## Authenticated staging Release

Use the `staging` flavor and `lib/main_staging.dart` for the internal iOS and
Android distribution candidate. Supply a private, untracked client configuration
with the following settings.

| Key | Staging value |
| --- | --- |
| `TIMEFIT_AX_AUTHENTICATED_CHAT` | `true` |
| `TIMEFIT_SUPABASE_URL` and `TIMEFIT_SUPABASE_PUBLISHABLE_KEY` | The isolated QA Auth project and its publishable client key |
| `TIMEFIT_AX_CHAT_ORIGIN` | Verified QA AX HTTPS origin, with no port override, path, query or fragment |
| `TIMEFIT_AX_MODEL_PROVIDER` | `openai-api` |
| `TIMEFIT_AX_LOCAL_QA` / `TIMEFIT_AX_USE_DIRECTORY` | `false` |
| `TIMEFIT_AX_SAAS_ORIGIN` | Optional verified QA TimeFit web origin for external schedule details |
| `TIMEFIT_AX_STAGING_USE_PRODUCTION_AUTH` | Explicit opt-in for a staging run approved to share the production Auth project |
| `TIMEFIT_AX_STAGING_AX_CA_DER` | Optional base64 DER QA trust certificate for the staging AX host |
| `TIMEFIT_AX_STAGING_CHAT_ONLY` | Explicit check of general authenticated chat against a server without schedule support. Leave the QA web origin unset. |

```sh
flutter build appbundle --release --flavor staging --target lib/main_staging.dart \
  --dart-define-from-file=<qa-client-config.json>
flutter build ios --release --no-codesign --flavor staging --target lib/main_staging.dart \
  --dart-define-from-file=<qa-client-config.json>
```

Use the validated QA proxy address when the server operator hands it over.
For staging the app pins Auth requests to the configured HTTPS origin, uses the
system certificate trust for Auth, and keeps credentials and chat storage in a
namespace derived from the configured Auth and AX origins. A staging AX
certificate, when configured, replaces the system trust roots for AX HTTPS
and WSS only. Start with an authorized test account for a new QA
namespace. Staging keeps the authorized schedule card visible when the QA
website is unavailable and omits the browser action until its QA URL is
configured. The staging WSS handshake requires `openai-api`,
`resultContractVersion=3`, and `schedulePreviewVersion=1` before sending a
command. The chat-only profile also accepts contract version 2 for general
chat. Supabase credentials for the server, model keys, and the schedule DSN
belong in the server's private configuration.

The unsigned iOS build checks compilation. TestFlight and Play distribution
require the approved signing identities and store records.

The user signs in directly. The SDK persists its own auth session. `getUser`
verifies the subject; a JWT session binding only fences local resources. The
user-scoped membership query and `ax_open_private_conversation` RPC use RLS and
the authenticated session. Python independently verifies JWT/session/authority
for each ticket and command. No client role or metadata grants authority.

The conversation UUID is persisted before the RPC. Normal app termination keeps
the authenticated, grant-scoped SQLite namespace. Explicit logout closes
admission synchronously, drains writes/worker, closes SQLite, then purges owned
data. A changed session or grant cannot replay requests from the old namespace.
Cleanup failure blocks new admission and offers a retry.

Outbox uses the original message/request ID and existing durable dispatch
checkpoint. Response loss is recovered with lookup of that ID. A confirmed
assistant response uses its separate remote ID and stable local mapping.
Transport availability is established with an authenticated WSS lookup that
does not create a model turn. A periodic wake avoids feeding claim/finish
database updates back into another claim. Foreground return revalidates auth
and authority; a disconnected transport is probed without sending a new turn.

The authenticated composition pins the canonical `v1.<sha256>` authority
revision from the authority RPC. It must match the server's authenticated
`connection.ready` revision before any lookup/send frame is written. A missing
or changed revision fails closed, pauses the worker and revalidates the grant;
pending requests are never replayed into a new grant generation. Foreground
return revalidates authority before waking an old worker, including a login
that finished while the app was in the background.

## Acceptance gates

- Offline tests: strict config/grant decoding; RPC timeout UUID reuse; restart
  persistence; lost receipt lookup; logout; stale auth response; grant rotation
  and rejection. These use synthetic identities and a fake provider only.
- Real owner-run app: sign in, open an authorized organization, send a minimal
  nonpersonal question, receive and store the GPT reply. Compare original IDs
  and assistant mapping in private app/server databases without logging bodies
  or tokens. Stop and relaunch the same installed app; check stable rows and
  zero duplicate dispatch.
- Independently verify public HTTPS and authenticated WSS. Unauthenticated WSS
  must be rejected. Preserve certificate verification.
- Register the endpoint and enable periodic signed refresh only after the real
  acceptance evidence is complete. TLS/readiness alone is insufficient.

## Endpoint changes

Use a fixed, verified HTTPS origin for staging. A staging origin change requires
a new candidate build. The existing dev debug composition for the production
Auth project can opt into `TIMEFIT_AX_USE_DIRECTORY=true` after acceptance and
registration. It resolves the origin through the authenticated production
gateway for each exchange. An expired, unavailable, or malformed record fails
closed. The original request ID and authority pin survive resolution changes.
Staging rejects the production directory setting.

## Isolated local SDK acceptance

Use the normal authenticated entrypoint and a signed QA account in an isolated
Auth project. Use loopback HTTPS for both Auth and AX on the iOS simulator.
Add these values to the untracked client config above.

| Key | Value |
| --- | --- |
| `TIMEFIT_AX_LOCAL_QA` | `true` |
| `TIMEFIT_AX_MODEL_PROVIDER` | `delegated-sdk` for the local Codex SDK server |
| `TIMEFIT_SUPABASE_URL` | Isolated Auth/API HTTPS origin on `127.0.0.1` or `[::1]` |
| `TIMEFIT_AX_CHAT_ORIGIN` | Approved AX HTTPS origin on `127.0.0.1` or `[::1]` |
| `TIMEFIT_AX_LOCAL_QA_CA_DER` | Base64 of the public QA trust certificate in DER format |

Use HTTPS certificates with a matching loopback subject alternative name. If
the two endpoints use distinct leaf certificates, use one QA CA to issue them.
For a QA certificate available as PEM, encode the public certificate with
`openssl x509 -in <qa-public-ca.pem> -outform DER | openssl base64 -A`.
Use the isolated Auth publishable key in the client config. Enter the QA
account credentials in the app. The app keeps local QA auth and chat files
under separate namespaces and requires the certificate for QA connections.
Pass the same Base64 DER value on all runtimes. The app registers DER with
the native iOS trust backend and uses the equivalent single PEM certificate
when the runtime requires PEM. Only the supplied certificate is trusted.

The loopback QA profile uses dev debug with a direct address. The hosted
staging profile and the production directory client expect `openai-api`. The app
checks the advertised provider before sending any chat frame. A mismatch
pauses automatic retries and preserves any existing dispatch checkpoint.
