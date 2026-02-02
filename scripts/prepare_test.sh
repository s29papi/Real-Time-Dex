#!/usr/bin/env bash
set -euo pipefail

# --- Config (override via env) ---
WALLET="${WALLET:-/home/usih/.config/linera/wallet.json}"
CHAIN_ID="${CHAIN_ID:-761f62d709008c57a8eafb9d374522aa13f0a87b68ec4221861c73e0d1b67ced}"
FAUCET_URL="${FAUCET_URL:-https://faucet.testnet-conway.linera.net}"

# Wasm build outputs (release)
FUNGIBLE_CONTRACT="target/wasm32-unknown-unknown/release/fungible_token_contract.wasm"
FUNGIBLE_SERVICE="target/wasm32-unknown-unknown/release/fungible_token_service.wasm"
TOKEN_FACTORY_CONTRACT="target/wasm32-unknown-unknown/release/token_factory_contract.wasm"
TOKEN_FACTORY_SERVICE="target/wasm32-unknown-unknown/release/token_factory_service.wasm"
MATCHING_ENGINE_CONTRACT="target/wasm32-unknown-unknown/release/matching_engine_contract.wasm"
MATCHING_ENGINE_SERVICE="target/wasm32-unknown-unknown/release/matching_engine_service.wasm"
FAUCET_CONTRACT="target/wasm32-unknown-unknown/release/faucet_contract.wasm"
FAUCET_SERVICE="target/wasm32-unknown-unknown/release/faucet_service.wasm"

# --- 0) Use provided chain id (no request-chain) ---


# --- 1) Create app instances (token_factory, matching_engine, faucet) ---
# Fill these with the ModuleId outputs from publish-module for each app.
TOKEN_FACTORY_MODULE_ID="${TOKEN_FACTORY_MODULE_ID:-08cd6f958ad8749505559b43355234586b0e8e19ec109c4c457c1e806b19ccfb5088ff5b4833c10ca552ad12f1e83508b98cc9809e415c7a13a2385d3b060bff00}"
MATCHING_ENGINE_MODULE_ID="${MATCHING_ENGINE_MODULE_ID:-4ad1e2e422d43b38f9b561d928c0cb87516b9dc65187bca00eb7795c8c5613f16cc644cee828acc989122e89e101b2240362a0f6ae475c519fc30baf562c283300}"
FAUCET_MODULE_ID="${FAUCET_MODULE_ID:-61ba7c8aa853db05d30a082d93c6706927817ce1009fa33d7bf4220cebdc7303320dc605f96180cb661dde31f1745f3ab16620739b827831f6c648ee8d63a8bc00}"

if [[ -z "$TOKEN_FACTORY_MODULE_ID" || -z "$MATCHING_ENGINE_MODULE_ID" || -z "$FAUCET_MODULE_ID" ]]; then
  echo "ERROR: Set TOKEN_FACTORY_MODULE_ID, MATCHING_ENGINE_MODULE_ID, FAUCET_MODULE_ID in env." >&2
  exit 1
fi

TOKEN_FACTORY_APP_ID="${TOKEN_FACTORY_APP_ID:-6f73ff9be1285e845b96b081a878d6deb003731faed827acdb1d01d6f6793c32}"
MATCHING_ENGINE_APP_ID="${MATCHING_ENGINE_APP_ID:-a1f3f13096226172f05308a9340ad809146ad07c9758a41d2b4b0f237f180c5b}"
FAUCET_APP_ID="${FAUCET_APP_ID:-ee14682ccbc2a93058f11c57b08789d6e8307037305a1a429f4638ae29cdd8ae}"

echo "TOKEN_FACTORY_APP_ID=$TOKEN_FACTORY_APP_ID"
echo "MATCHING_ENGINE_APP_ID=$MATCHING_ENGINE_APP_ID"
echo "FAUCET_APP_ID=$FAUCET_APP_ID"

# --- 4) Configure app links ---
# 4a) set matching engine app id inside token_factory
linera --wallet "$WALLET" \
  service "$TOKEN_FACTORY_APP_ID" \
  --query "mutation { setMatchingEngine(appId: \"$MATCHING_ENGINE_APP_ID\") }"

# 4b) set wLin app id inside matching_engine and faucet
# Create wLin app from fungible token module id (set WALLET and module id accordingly).
FUNGIBLE_MODULE_ID="${FUNGIBLE_MODULE_ID:-e3a6b6980e29b0e964f9ae2383d7b6c6b6b00d423c6177afaeafd2184d6877b7d432274a1870db3f5802feb39cc98b020a0ed0043289d4a806fa801a05fb337a00}"
if [[ -z "$FUNGIBLE_MODULE_ID" ]]; then
  echo "ERROR: Set FUNGIBLE_MODULE_ID in env (from publish-module)." >&2
  exit 1
fi

# Create wLin app with minter_app_id = faucet app id
WLIN_APP_ID="${WLIN_APP_ID:-a8135d8139a5e9a1d756c95d8d006298764248b5459219f9e84452cec5bf2829}"
if [[ -z "$WLIN_APP_ID" ]]; then
  WLIN_APP_ID=$(linera --wallet "$WALLET" create-application "$FUNGIBLE_MODULE_ID" \
    --json-parameters '{"ticker_symbol":"wLin","minter_app_id":"'$FAUCET_APP_ID'"}' \
    --json-argument '{"balances":[]}' | tail -n 1)
fi

echo "WLIN_APP_ID=$WLIN_APP_ID"

linera --wallet "$WALLET" \
  service "$MATCHING_ENGINE_APP_ID" \
  --query "mutation { setWlinApp(appId: \"$WLIN_APP_ID\") }"

linera --wallet "$WALLET" \
  service "$FAUCET_APP_ID" \
  --query "mutation { setWlinApp(appId: \"$WLIN_APP_ID\") }"

# --- 5) Create a token + pool (via token_factory) ---
# The user/operator provides a signed create-token payload.
# NOTE: signature_hex must be produced off-chain by the user wallet.
# Replace <SIG_HEX> and owner with your actual signer.

CREATE_TOKEN_PAYLOAD='{"owner":"<OWNER>","metadata":{"name":"Test","symbol":"TST","decimals":9},"initial_supply":"800000000"}'
linera --wallet "$WALLET" \
  service "$TOKEN_FACTORY_APP_ID" \
  --query "mutation { createToken(request: { payload: $CREATE_TOKEN_PAYLOAD, signatureHex: \"<SIG_HEX>\" }) }"

# --- 6) Buy/Sell via matching_engine ---
# Requires user approve() on wLin/token and signed trade payloads.
# Fill in signatures and owners accordingly.

# Done.
