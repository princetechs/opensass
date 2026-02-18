# Task 043: WhatsApp & Discord Channel Support

## Objective
Allow users to connect WhatsApp and Discord to their AI agents, in addition to Telegram.

## Current State
- Only Telegram bot token supported in project form + ConfigBuilder
- OpenClaw natively supports WhatsApp (QR pairing via Baileys) and Discord (bot token)

## Architecture

### Discord (straightforward)
- Same pattern as Telegram: user provides a Discord bot token
- ConfigBuilder generates Discord channel config
- Token stored in `project.settings["discord_bot_token"]`

### WhatsApp (QR-based pairing)
- WhatsApp uses QR code scanning — no API token
- User enables WhatsApp in settings → container starts with WhatsApp enabled
- User must scan QR code from the container's WhatsApp session
- **QR flow**: Container generates QR → we proxy it to the user via webchat or project show page
- Config: `channels.whatsapp.enabled: true, dmPolicy: "pairing"`
- WhatsApp session data persists in the container volume

## Steps

### Step 1: Database — Add channel settings
No migration needed — using `project.settings` JSON column:
- `settings["discord_bot_token"]` — Discord bot token
- `settings["whatsapp_enabled"]` — Boolean, enables WhatsApp channel
- `settings["channels"]` — Array of enabled channel names for display

### Step 2: Update Project Form (new.html.erb)
- Rename "Telegram Bot" section → "Messaging Channels"
- Add Discord bot token field (optional, same style as Telegram)
- Add WhatsApp toggle (checkbox: "Enable WhatsApp — you'll scan a QR code after deploy")
- Keep Telegram field as-is

### Step 3: Update ConfigBuilder
Add Discord and WhatsApp channel configs:
```ruby
# Discord
if discord_token.present?
  config[:channels][:discord] = { enabled: true, token: discord_token }
  config[:plugins][:entries][:discord] = { enabled: true }
end

# WhatsApp
if whatsapp_enabled?
  config[:channels][:whatsapp] = { enabled: true, dmPolicy: "pairing", allowFrom: [] }
  config[:plugins][:entries][:whatsapp] = { enabled: true }
end
```

### Step 4: Update ProjectsController#create
- Accept `discord_bot_token` param, store in settings
- Accept `whatsapp_enabled` param, store in settings

### Step 5: Update Settings Page (projects/show.html.erb)
- Show Discord token field in settings
- Show WhatsApp enable/disable toggle
- For WhatsApp: show "Scan QR" button that opens webchat where user can run `openclaw channels login --channel whatsapp`

### Step 6: Update ConfigUpdater
- Include Discord/WhatsApp in live config updates

### Step 7: Update Landing Page
- Change "Telegram" references to "Telegram, WhatsApp & Discord"
- Update social posts

## Test Cases
1. New project with Discord token → config includes discord channel
2. New project with WhatsApp enabled → config includes whatsapp channel
3. New project with all 3 channels → config includes all
4. Settings update: add Discord token to existing project → config updated
5. Settings update: enable WhatsApp on existing project → config updated
6. ConfigBuilder generates correct Discord config structure
7. ConfigBuilder generates correct WhatsApp config structure
8. Landing page shows all 3 channels

## Success Criteria
- [ ] Users can provide Discord bot token during project creation
- [ ] Users can enable WhatsApp during project creation
- [ ] ConfigBuilder generates correct multi-channel configs
- [ ] Settings page allows adding/changing channels post-deploy
- [ ] Live config updates work for channel changes

## Notes
- WhatsApp QR pairing is the trickiest part — user needs to interact with the running container
- WhatsApp session persists in container volume (`/home/node/.openclaw/`)
- Discord requires user to create bot at discord.com/developers first
- Consider: WhatsApp might need webchat enabled temporarily for QR scanning
