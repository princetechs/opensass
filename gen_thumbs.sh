#!/bin/bash
API_KEY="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"
OUTDIR="/home/ec2-user/.openclaw/workspace/opensass/public/og"
SUFFIX=", no text, no words, no letters, no writing in the image, digital illustration, high quality"

declare -A POSTS
POSTS=(
["how-to-host-claude-ai-on-telegram-complete-guide"]="futuristic smartphone with glowing AI chat bubbles floating above it, blue holographic tones, clean dark background"
["openclaw-hosting-made-simple-no-devops-required"]="minimalist cloud server room with soft blue LED lights, one-click button glowing on a sleek console"
["chatgpt-vs-claude-vs-gemini-ai-bot-comparison"]="three distinct AI brain holograms side by side in different colors (orange, purple, blue), comparison concept"
["run-ai-assistant-under-50-month"]="cute piggy bank sitting on a miniature server rack, warm golden lighting, budget tech concept"
["byok-bring-your-own-api-key-explained"]="glowing golden key floating above a laptop keyboard, digital particles, dark tech background"
["personal-ai-bot-whatsapp-setup-guide"]="smartphone with green chat interface showing AI assistant conversation, warm lighting, cozy desk"
["managed-ai-hosting-vs-diy-server-comparison"]="split composition: left side messy tangled server cables, right side clean minimal cloud, dramatic contrast"
["openclaw-vs-self-hosted-server-cost-analysis"]="elegant balance scale with a glowing server on one side and gold coins on other, dark background"
["top-5-personal-ai-assistant-use-cases-2026"]="person interacting with a holographic AI assistant floating above their desk, futuristic office, warm blue tones"
["getting-started-1mins-deploy-ai-bot-60-seconds"]="small rocket launching from an open laptop screen, speed lines, vibrant energy, startup concept"
["ai-email-assistant-manage-inbox-automatically"]="clean computer screen showing organized email inbox with AI sorting animations, blue accent lighting"
["ai-calendar-scheduling-assistant-guide"]="floating digital calendar with AI highlight markers, modern office background, purple and blue tones"
["ai-customer-support-bot-small-business"]="friendly humanoid robot sitting at a modern help desk, warm welcoming lighting, customer service concept"
["ai-research-assistant-web-search-reports"]="magnifying glass hovering over holographic data visualizations and charts, research lab aesthetic"
["ai-smart-home-assistant-control-devices"]="modern living room with connected smart devices (lights, thermostat, speaker) all linked by subtle glowing lines to central AI hub"
["ai-finance-tracking-expense-management"]="sleek financial dashboard on a tablet with glowing chart overlays, dark professional background, green accent for money"
["ai-real-time-translation-multilingual-chat"]="globe surrounded by floating speech bubbles in different scripts (Hindi, Chinese, Arabic, English), colorful, connected"
["ai-devops-assistant-server-monitoring-chat"]="dark terminal screens with green monitoring dashboards, server rack in background, cyberpunk aesthetic"
["whatsapp-risks-ai-agents-openclaw"]="shield with caution symbol hovering above a smartphone, security concept, amber and red warning tones"
)

SUCCESS=0
FAIL=0
FAILED_SLUGS=""

for slug in "${!POSTS[@]}"; do
  prompt="${POSTS[$slug]}${SUFFIX}"
  echo ">>> Generating: $slug"
  
  RESPONSE=$(curl -s --max-time 120 https://api.openai.com/v1/images/generations \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer $API_KEY" \
    -d "$(jq -n --arg p "$prompt" '{model:"dall-e-3",prompt:$p,n:1,size:"1792x1024",quality:"standard",response_format:"url"}')")
  
  URL=$(echo "$RESPONSE" | jq -r '.data[0].url // empty')
  
  if [ -z "$URL" ]; then
    echo "FAIL: $slug - $(echo "$RESPONSE" | jq -r '.error.message // "unknown error"')"
    FAIL=$((FAIL+1))
    FAILED_SLUGS="$FAILED_SLUGS $slug"
  else
    curl -s --max-time 60 -o "$OUTDIR/${slug}.png" "$URL"
    if [ -f "$OUTDIR/${slug}.png" ] && [ -s "$OUTDIR/${slug}.png" ]; then
      echo "OK: $slug ($(du -h "$OUTDIR/${slug}.png" | cut -f1))"
      SUCCESS=$((SUCCESS+1))
    else
      echo "FAIL: $slug - download failed"
      FAIL=$((FAIL+1))
      FAILED_SLUGS="$FAILED_SLUGS $slug"
    fi
  fi
done

echo ""
echo "=== SUMMARY ==="
echo "Success: $SUCCESS / 19"
echo "Failed: $FAIL"
[ -n "$FAILED_SLUGS" ] && echo "Failed slugs:$FAILED_SLUGS"
