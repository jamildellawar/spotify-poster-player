# Spotify Poster Player

An iOS app that lets you tap NFC tags on album posters to instantly play music on Spotify. Scan a poster, hear the album.

## Features

- **NFC Scan & Play** — Tap an NFC tag to start playing the linked album or playlist on Spotify
- **Tag Setup Wizard** — 4-step flow: scan a blank tag, search for music, write the tag, save to backend
- **Spotify Search** — Search albums and playlists or paste a Spotify link directly
- **Device Picker** — Choose which Spotify Connect device to play on
- **Now Playing** — Live playback info with artwork, play/pause, and skip controls
- **Tag Management** — View and delete all configured tags
- **Tag Diagnostics** — Technical analysis tool showing tag type, UID, memory size, NDEF status
- **Home Screen Widget** — One-tap "Quick Scan" widget to launch straight into NFC scanning
- **Offline Cache** — Tag lookups are cached locally so previously scanned tags work without network

## How It Works

```
┌──────────┐    NFC tap     ┌──────────────┐   deep link    ┌──────────┐
│  Poster  │ ──────────────>│  iPhone NFC  │ ─────────────> │   App    │
│  + Tag   │                │   Reader     │                │          │
└──────────┘                └──────────────┘                └────┬─────┘
                                                                 │
                                                    ┌────────────┼────────────┐
                                                    ▼            ▼            ▼
                                              ┌──────────┐ ┌──────────┐ ┌──────────┐
                                              │ Tag API  │ │ Spotify  │ │  Cache   │
                                              │ (AWS)    │ │ Web API  │ │ (local)  │
                                              └──────────┘ └──────────┘ └──────────┘
```

Each NFC tag stores a URI like `spotifyposter://play?id=<TAG_UID>`. When scanned, iOS opens the app via the URL scheme. The app looks up the tag UID against the backend (or local cache) to find the linked Spotify URI, then starts playback.

## Tech Stack

| Layer | Technology |
|-------|-----------|
| iOS App | SwiftUI, CoreNFC, `@Observable` (iOS 17+) |
| Auth | Spotify OAuth2 with PKCE |
| Token Storage | iOS Keychain |
| Backend | AWS Lambda (Python 3.12), API Gateway, DynamoDB |
| Infrastructure | AWS CDK v2 (TypeScript) |
| Widget | WidgetKit (static, small size) |

## Project Structure

```
├── Spotify Poster Player/          # iOS app
│   ├── Models/                     # Data types (Token, Album, Tag, etc.)
│   ├── Services/                   # Auth, playback, NFC, API, cache
│   ├── State/                      # AppState — central state + URL routing
│   ├── Utilities/                  # PKCE, URL parsing, NDEF encoding, secrets
│   ├── Views/                      # All SwiftUI screens
│   ├── Secrets.plist               # Your credentials (gitignored)
│   └── Secrets.example.plist       # Template for credentials
├── ScanWidget/                     # Home screen widget extension
├── Spotify Poster PlayerTests/     # Unit tests
└── backend/                        # AWS CDK + Lambda
    ├── lib/spotify-poster-stack.ts # Infrastructure definition
    └── lambda/handler.py           # API handler
```

## Prerequisites

- **Xcode 15+** with iOS 17+ SDK
- **Physical iPhone** — NFC doesn't work in the simulator
- **NFC tags** — NTAG213, NTAG215, or NTAG216 recommended (any ISO 14443 Type A)
- **Spotify account** — Premium required for playback control
- **Spotify Developer App** — Register at [developer.spotify.com/dashboard](https://developer.spotify.com/dashboard)
- **AWS account** — For deploying the tag backend (optional if using an existing backend)
- **Node.js 18+** — For CDK deployment

## Setup

### 1. Clone and configure credentials

```bash
git clone https://github.com/jamildellawar/spotify-poster-player.git
cd spotify-poster-player
```

Copy the secrets template and fill in your values:

```bash
cp "Spotify Poster Player/Secrets.example.plist" \
   "Spotify Poster Player/Secrets.plist"
```

Edit `Secrets.plist` with:

| Key | Where to get it |
|-----|----------------|
| `SPOTIFY_CLIENT_ID` | [Spotify Developer Dashboard](https://developer.spotify.com/dashboard) — create an app, copy Client ID |
| `TAG_API_BASE_URL` | Output from `cdk deploy` (see backend setup below) |
| `TAG_API_KEY` | `aws apigateway get-api-key --api-key <KEY_ID> --include-value` |

In your Spotify Developer App settings, add `spotifyposter://callback` as a redirect URI.

### 2. Deploy the backend

```bash
cd backend
npm install
npx cdk deploy
```

CDK outputs the `ApiUrl` and `ApiKeyId`. Use these to fill in `Secrets.plist`.

To retrieve the API key value:
```bash
aws apigateway get-api-key --api-key <ApiKeyId from output> --include-value
```

### 3. Build and run

```bash
open "Spotify Poster Player.xcodeproj"
```

Select the **Spotify Poster Player** scheme, connect your iPhone, and run (Cmd+R).

## Backend API

The Lambda handles tag CRUD operations behind API Gateway with API key auth.

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/tags?limit=50&startKey=X` | List tags (paginated) |
| `GET` | `/tags/{tagId}` | Get a single tag |
| `PUT` | `/tags/{tagId}` | Create or update a tag |
| `DELETE` | `/tags/{tagId}` | Delete a tag |

**Validation rules:**
- Tag ID: 8–14 hex characters
- Spotify URI: `spotify:album:<id>` or `spotify:playlist:<id>`
- Album/artist names: max 300 characters

Records include `createdAt` and `updatedAt` timestamps (ISO 8601 UTC).

## URL Scheme

The app registers the `spotifyposter://` URL scheme for deep linking:

| URL | Action |
|-----|--------|
| `spotifyposter://play?id=<TAG_UID>` | Look up tag and start playback |
| `spotifyposter://callback?code=<CODE>` | Handle Spotify OAuth callback |
| `spotifyposter://scan` | Open the app and start NFC scanning |

The home screen widget uses the `scan` action for one-tap access.

## Tag Setup Flow

1. **Scan** — Read the factory UID from a blank NFC tag
2. **Search** — Find an album or playlist on Spotify (or paste a link)
3. **Write** — Write an NDEF URI record (`spotifyposter://play?id=<UID>`) to the tag
4. **Save** — Store the UID → Spotify URI mapping in the backend

After setup, anyone with the app can scan the tag to play that album.

## Testing

Unit tests cover the core utilities and services:

```bash
# Run from Xcode: Cmd+U
# Or from CLI:
xcodebuild test \
  -scheme "Spotify Poster Player" \
  -destination "platform=iOS Simulator,name=iPhone 16"
```

Test coverage includes NFC payload parsing, URL scheme routing, Keychain storage, auth token handling, and API service mocking.
