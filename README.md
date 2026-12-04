<div align="center">

<img src="assets/logo.jpg" alt="FemWise" width="120">

# FemWise

A PCOS wellness companion for Android with cycle tracking, ingredient label reviews, and guided self-care.

[Website](https://femwise-website.vercel.app/) · [Download APK](https://femwise-website.vercel.app/#download) · [Source repository](https://github.com/ayushyadav0707/femwise) · [Render setup](RENDER_SCANNER_SETUP.md)

</div>

## Features

| Feature | What you can do |
| --- | --- |
| Cycle tracking | Record flow, mood, symptoms, and notes. Browse past entries and see estimates based on your cycle profile. |
| Ingredient scanner | Photograph a label, pick an image, or enter ingredients. Get category notes, a summary, and limitations. |
| Guided self-care | Follow routines for stress, anxiety, or insomnia. Use on-device pose matching or continue with a timer. |
| Guest and demo modes | Start without signing in. Sample history is stored separately from personal records. |

Cycle records stay on the phone in encrypted storage. The scanner reads images on the phone and sends ingredient text to the backend for review. MoveNet processes pose frames on-device.

## How it works

```mermaid
flowchart LR
    App["Flutter app"]
    Records[("Local cycle records")]
    Camera["MoveNet pose matching"]
    OCR["ML Kit text recognition"]
    API["FastAPI on Render"]
    Mongo[("MongoDB Atlas")]
    Groq["Groq · extract ingredients"]
    Gemini["Gemini · write review"]

    App --> Records
    App --> Camera
    App --> OCR --> API
    API --> Mongo
    API --> Groq --> Gemini
```

The backend uses MongoDB for anonymous scanner sessions and rate limits. Groq extracts the ingredient names and the backend checks that they appear on the label. Gemini receives the validated list to write the review. The app includes the scanner’s disclosure and limitations with each result.

## Android builds

The app supports Android 6.0 and newer. The site package includes separate APKs for **64-bit ARM** and **32-bit ARM** devices.

To make a local test APK from the repository:

```powershell
flutter pub get
flutter build apk --debug
```

For the compact website downloads, build signed releases for both ARM architectures. Set up your signing configuration from [android/key.properties.example](android/key.properties.example) first.

```powershell
flutter build apk --release --split-per-abi --target-platform=android-arm,android-arm64
```

## Landing page

The [website source](website/index.html) includes app features, development screenshots, and Android installation instructions.

<img src="website/assets/screens/4.jpg" alt="Cycle setup" width="150"> <img src="website/assets/screens/14.jpg" alt="Guided routines" width="150">

To prepare the static site and attach both signed APKs, run the packaging script from the repository root.

```powershell
.\scripts\Prepare-Website.ps1
```

The script prints the versioned folder under `build/website/`. Serve that folder to preview the site with both APK links. Deploy the folder with Vercel's compressed upload mode.

```powershell
npx vercel deploy --prod --archive=tgz --cwd build/website/femwise-1.0.7
```

Use the folder printed by the script if the version changes. If Vercel asks you to link a project, select the existing `femwise-website` project in your account. The static website needs no API keys or database credentials.

This project is deployed from the prepared folder because it contains the signed APKs alongside the website. A GitHub deployment from the repository root will return 404 because the homepage lives in `website/` and the generated deployment folder is excluded from Git.

## Backend and project links

| Resource | Link |
| --- | --- |
| Vercel | [FemWise website](https://femwise-website.vercel.app/) · [APK downloads](https://femwise-website.vercel.app/#download) · [Website source](website/index.html) |
| GitHub | [ayushyadav0707/femwise](https://github.com/ayushyadav0707/femwise) |
| Render API | [Health check](https://femwise-oj0o.onrender.com/health) · [Scanner status](https://femwise-oj0o.onrender.com/food/status) · [API docs](https://femwise-oj0o.onrender.com/docs) |
| Render deployment | [Setup instructions](RENDER_SCANNER_SETUP.md) · [Render Blueprint](render.yaml) |
| Local backend variables | [Environment template](backend/.env.example) |

For local backend development, start MongoDB and copy `backend/.env.example` to `backend/.env` if it doesn’t exist. Configure `MONGODB_URI`, `GROQ_API_KEY`, and `GEMINI_API_KEY` in the local file.

```powershell
Set-Location backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-accounts.txt
.\.venv\Scripts\python.exe -m uvicorn account_api:app --env-file .env --host 0.0.0.0 --port 8002 --reload
```

From the repository root, you can point the Android emulator at that backend:

```powershell
flutter run --dart-define=ACCOUNT_API_URL=http://10.0.2.2:8002
```

## Roadmap

- [ ] Cycle estimates that learn from logged history
- [ ] Barcode lookup for packaged foods
- [ ] More guided self-care routines
- [ ] Google Play release

Maintained by Ayush.
