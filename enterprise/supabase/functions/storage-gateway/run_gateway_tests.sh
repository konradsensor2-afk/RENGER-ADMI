#!/usr/bin/env bash
# Testy integracyjne storage-gateway na prawdziwych usługach:
#  * PostgreSQL (czysta baza + migracje 0001–0006 + atrapa Supabase Auth)
#  * emulator S3 „moto” z WŁĄCZONĄ weryfikacją IAM / podpisu SigV4
#  * Azurite (oficjalny emulator Azure Blob Storage, weryfikacja Shared Key)
#  * RENGER Storage Agent (katalog tymczasowy jako NAS)
# Wymaga: psql (PGHOST/PGPORT/PGUSER), deno, node, python3 z moto[server] i boto3, npx azurite.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"; ROOT="$DIR/../../.."
WORK="$(mktemp -d)"; trap 'pkill -P $$ 2>/dev/null; pkill -f "location $WORK" 2>/dev/null; kill $(jobs -p) 2>/dev/null || true; rm -rf "$WORK"' EXIT
DB="renger_gw_$$"
export PGOPTIONS="-c client_min_messages=warning"
psql -q -d postgres -c "drop database if exists $DB" -c "create database $DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$ROOT/supabase/tests/00_supabase_auth_shim.sql"
for m in "$ROOT"/supabase/migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$m" >/dev/null; done
psql -q -v ON_ERROR_STOP=1 -d "$DB" <<'SQL'
grant all on all tables in schema public to service_role;
insert into auth.users(email) values ('adam@sk.test'),('kom@sk.test'),('och@sk.test'),('pat@sk.test'),('pat2@sk.test');
update public.sk_profiles set is_active = true, role = case email when 'adam@sk.test' then 'super_admin' when 'kom@sk.test' then 'komendant'
  when 'och@sk.test' then 'ochrona' else 'patrol' end;
SQL

# --- S3 z IAM: pierwsze 4 operacje bez podpisu (utworzenie użytkownika, klucza, polityki, kosza), potem pełna weryfikacja
INITIAL_NO_AUTH_ACTION_COUNT=4 python3 -m moto.server -p 5005 >"$WORK/moto.log" 2>&1 &
# --- Azurite (Shared Key wymagany)
npx --prefix "${AZURITE_PREFIX:-/tmp/azr}" azurite-blob --silent --disableTelemetry --skipApiVersionCheck --location "$WORK/azurite" --blobPort 10000 >"$WORK/azurite.log" 2>&1 &
# --- RENGER Storage Agent
export AGENT_KEY="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')" AGENT_ROOT="$WORK/nas"
RENGER_AGENT_ROOT="$AGENT_ROOT" RENGER_AGENT_KEY="$AGENT_KEY" RENGER_AGENT_PORT=8799 node "$ROOT/server/storage-agent/agent.mjs" >"$WORK/agent.log" 2>&1 &
for p in 5005 10000 8799; do for i in $(seq 1 50); do (echo > /dev/tcp/127.0.0.1/$p) 2>/dev/null && break; sleep 0.2; done; done

read -r S3_KEY_ID S3_SECRET < <(python3 - <<'PY'
import boto3, json
kw = dict(endpoint_url="http://127.0.0.1:5005", region_name="eu-central-1", aws_access_key_id="x", aws_secret_access_key="x")
iam = boto3.client("iam", **kw)
iam.create_user(UserName="renger-gateway")
k = iam.create_access_key(UserName="renger-gateway")["AccessKey"]
iam.put_user_policy(UserName="renger-gateway", PolicyName="renger", PolicyDocument=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"s3:*","Resource":"*"}]}))
s3 = boto3.client("s3", **{**kw, "aws_access_key_id": k["AccessKeyId"], "aws_secret_access_key": k["SecretAccessKey"]})
s3.create_bucket(Bucket="renger-test", CreateBucketConfiguration={"LocationConstraint": "eu-central-1"})
print(k["AccessKeyId"], k["SecretAccessKey"])
PY
)
# kontener Azurite (przez adapter, czyli z podpisem Shared Key)
node -e '
const c=require("crypto");const acc="devstoreaccount1",key=Buffer.from("Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==","base64");
const d=new Date().toUTCString(),v="2021-08-06";const s=["PUT","","","","","","","","","","","","x-ms-date:"+d+"\nx-ms-version:"+v+"\n/"+acc+"/"+acc+"/renger-test\nrestype:container"].join("\n");
fetch("http://127.0.0.1:10000/devstoreaccount1/renger-test?restype=container",{method:"PUT",headers:{"x-ms-date":d,"x-ms-version":v,authorization:"SharedKey "+acc+":"+c.createHmac("sha256",key).update(s).digest("base64")}}).then(r=>{if(r.status!==201)throw new Error("Azurite "+r.status)});'

export S3_KEY_ID S3_SECRET S3_ENDPOINT="http://127.0.0.1:5005" AZ_ENDPOINT="http://127.0.0.1:10000/devstoreaccount1" AGENT_URL="http://127.0.0.1:8799"
export TEST_DB="$DB"
cd "$DIR"
set +e
deno test --allow-net --allow-env --allow-read --allow-write --allow-sys gateway_test.ts
RC=$?
set -e
psql -q -d postgres -c "drop database if exists $DB" >/dev/null 2>&1 || true
exit $RC
