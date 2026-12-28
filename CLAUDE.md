# Prayers

## Sending a build to TestFlight

When I ask to "send to TestFlight", run `scripts/testflight-mac.sh` from this
Mac and tell me the build number it prints.

- If the script stops, show me why. Don't work around it.
- Never revoke, reset or delete a certificate. If signing needs a new one,
  stop and ask me.
- `scripts/testflight-mac.sh --check` does everything except the upload.
