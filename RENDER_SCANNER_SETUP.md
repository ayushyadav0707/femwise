# Deploy the FemWise API on your Render account

FemWise uses one Python web service for anonymous scanner sessions and ingredient review. MongoDB handles sessions and rate limits. Groq extracts ingredient names from label text and Gemini receives the extracted list to write the review. Tracking profiles and logs in the guest app stay on the phone.

## Create the service

Connect your GitHub repository to Render under your own account. If `render.yaml` is already on the branch you want to deploy, create a Blueprint from it. You can also create a Python Web Service directly from the existing repository with these settings.

| Render setting | Value |
| --- | --- |
| Root directory | `backend` |
| Runtime | Python |
| Build command | `python -m pip install -r requirements.txt` |
| Start command | `uvicorn account_api:app --host 0.0.0.0 --port $PORT` |
| Health check path | `/health` |
| Python version | `PYTHON_VERSION=3.12.14` |

Deploy the GitHub branch containing the Groq and Gemini changes. In the Render dashboard, open the service's **Environment** page and add these variables.

| Variable | Value |
| --- | --- |
| `MONGODB_URI` | Connection string for your MongoDB deployment |
| `GROQ_API_KEY` | Inference API key from the [GroqCloud API Keys](https://console.groq.com/keys) |
| `GEMINI_API_KEY` | Gemini API key from [Google AI Studio](https://aistudio.google.com/api-keys) |

Set `MONGODB_DATABASE` to use a database name other than `femwise`. If using MongoDB Atlas, configure its network access for the Render service. You can override `GROQ_MODEL` and `GEMINI_MODEL`, which default to `qwen/qwen3.8-27b` and `gemini-3.1-flash-lite`.

The Blueprint selects Render's free instance for testing. Its first request after an idle period can take longer while the service starts.

## Verify the new URL and build the APK

1. Open `/health` on the new HTTPS URL and check for an `ok` response from MongoDB.
2. Open `/food/status` and check that `version` is `2` and `analysis_configured` is `true`. The response also reports whether each provider key is configured. Submit a synthetic label through the app to verify that both stages succeed.
3. Build with the new HTTPS URL. Use the existing signing key if you want Android to update the installed app and keep its data.

```powershell
$apiUrl = 'https://YOUR-SERVICE.onrender.com'
flutter build apk --release --split-per-abi "--dart-define=ACCOUNT_API_URL=$apiUrl"
python scripts/VerifyApk.py build/app/outputs/flutter-apk/app-arm64-v8a-release.apk --api-url $apiUrl
```

The packaged-food scanner defaults to the account API URL. Leave `PACKAGED_FOOD_API_URL` unset so both scanner sessions and ingredient review use the new service. The APK must be rebuilt with the new URL before an existing installation uses it.

[Render FastAPI guide](https://render.com/docs/deploy-fastapi) · [Render environment variables](https://render.com/docs/configure-environment-variables)
