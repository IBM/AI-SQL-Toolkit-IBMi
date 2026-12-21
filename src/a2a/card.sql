-- ## A2A agent discovery
--
-- #### **Function:** `a2a_get_agent_card_v1`
--
-- **Description:** Gets the Agent Card of an A2A agent (`GET /.well-known/agent-card.json`). The card
-- describes the agent: its name, its skills, the interfaces it offers and how to authenticate. Use it
-- to find the `url` of the agent's `HTTP+JSON` interface (`supportedInterfaces`), which is the base
-- URL that the other `a2a_*_v1` functions call.
--
-- The card is read from the base URL plus `/.well-known/agent-card.json`. Agents that publish the
-- card at the root of their host, but serve the protocol under a path, need `base_url` set to the
-- host alone for this call.
--
-- **Input parameters:**
-- - `api_key_` (optional): API key for authentication. If not provided, uses the configured key.
-- - `base_url` (optional): Base URL of the agent. If not provided, uses the configured URL.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The Agent Card as JSON. Signals SQLSTATE `38002` if the agent answers with an HTTP error.
create or replace function aisqltkt.a2a_get_agent_card_v1(
  api_key_ varchar(8000) ccsid 1208 default NULL,
  base_url varchar(1000) ccsid 1208 default NULL
)
  returns clob(2G) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  return aisqltkt.a2a_request('GET', aisqltkt.a2a_getbaseurl(base_url) concat '/.well-known/agent-card.json', null, api_key_);
end;
