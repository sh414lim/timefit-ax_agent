# Authenticated external chat acceptance

This composition connects the existing ChatScreen, session coordinator, Drift
repository, Outbox worker and production HTTPS/WSS adapter. The default app and
production bootstrap guard remain unchanged. It is restricted to explicit dev
debug opt-in, using the normal `lib/main.dart` entrypoint.

Provide an untracked JSON file with `TIMEFIT_AX_AUTHENTICATED_CHAT=true`,
`TIMEFIT_SUPABASE_URL`, `TIMEFIT_SUPABASE_PUBLISHABLE_KEY` and
`TIMEFIT_AX_CHAT_ORIGIN`. Only the project's modern publishable key belongs in
this file. Server secrets, tokens and passwords never belong in Dart defines.

```sh
flutter run --debug --flavor dev --target lib/main.dart \
  --dart-define-from-file=<private-client-config.json> --device-id=<owned-simulator>
```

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

This change edits no existing chat/home UI files, production identity/signing,
container entrypoint, operational secrets or database schema. It is not a
production mobile release.

After real acceptance and endpoint registration, the operator may explicitly
enable `TIMEFIT_AX_USE_DIRECTORY=true`. This uses the authenticated gateway's
exact directory v1 contract and discovers the current HTTPS origin for each
exchange. Unavailable/expired/malformed records or auth failures have no static
fallback. The server authority pin and original request IDs remain unchanged
across a URL rotation. The current pre-registration acceptance build keeps
directory mode disabled; this does not activate a production mobile release.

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

The local QA profile is debug-only and disallows directory discovery. The
default profile and directory still expect `openai-api`. Use an approved
project-key QA connection with `openai-api` if one is provisioned. The app
checks the advertised provider before sending any chat frame. A mismatch
pauses automatic retries and preserves any existing dispatch checkpoint.
