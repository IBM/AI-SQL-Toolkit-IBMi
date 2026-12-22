-- ## A2A task functions
--
-- An agent may answer a message with a task that keeps running after the call has returned, for
-- example when `return_immediately` is set. These functions check on such a task and cancel it. The
-- task id comes from the `id` field of the response to `a2a_send_message_json_v1`.
--
-- #### **Function:** `a2a_get_task_v1`
--
-- **Description:** Gets the current state of a task (`GET /tasks/{id}`).
--
-- **Input parameters:**
-- - `TASK_ID` (required): The id of the task.
-- - `options` (optional): JSON object containing optional parameters:
--   - `history_length`: The number of recent messages of the task's history to return.
-- - `api_key_` (optional): API key for authentication. If not provided, uses the configured key.
-- - `base_url` (optional): Base URL of the agent. If not provided, uses the configured URL.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The task as JSON. Its state is in `status.state`, for example `TASK_STATE_WORKING` or
--   `TASK_STATE_COMPLETED`. Use `a2a_response_text_v1` to get its text. Signals SQLSTATE `38002` if
--   the agent answers with an HTTP error, for example when the task does not exist.
create or replace function aisqltkt.a2a_get_task_v1(
  task_id varchar(200) ccsid 1208,
  options varchar(32000) ccsid 1208 default '{}',
  api_key_ varchar(8000) ccsid 1208 default NULL,
  base_url varchar(1000) ccsid 1208 default NULL
)
  returns clob(2G) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  declare task_url varchar(32000) ccsid 1208;
  declare history_length integer;

  if (task_id is null or trim(task_id) = ''
      or task_id like '%/%' or task_id like '%?%' or task_id like '%#%' or task_id like '% %') then
    signal sqlstate '38002' set message_text = 'task_id must be a task id returned by the agent.';
  end if;

  set task_url = aisqltkt.a2a_getbaseurl(base_url) concat '/tasks/' concat trim(task_id);
  set history_length = json_value(options, 'lax $.history_length');
  if (history_length is not null) then
    set task_url = task_url concat '?historyLength=' concat history_length;
  end if;

  return aisqltkt.a2a_request('GET', task_url, null, api_key_);
end;

-- #### **Function:** `a2a_cancel_task_v1`
--
-- **Description:** Asks the agent to cancel a task (`POST /tasks/{id}:cancel`).
--
-- **Input parameters:**
-- - `TASK_ID` (required): The id of the task.
-- - `api_key_` (optional): API key for authentication. If not provided, uses the configured key.
-- - `base_url` (optional): Base URL of the agent. If not provided, uses the configured URL.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The task as JSON, with its state after the cancellation. Signals SQLSTATE `38002` if the agent
--   answers with an HTTP error, for example when the task cannot be canceled because it has already
--   finished.
create or replace function aisqltkt.a2a_cancel_task_v1(
  task_id varchar(200) ccsid 1208,
  api_key_ varchar(8000) ccsid 1208 default NULL,
  base_url varchar(1000) ccsid 1208 default NULL
)
  returns clob(2G) ccsid 1208
  modifies sql data
  not deterministic
  no external action
  set option usrprf = *user, dynusrprf = *user, commit = *none
begin
  if (task_id is null or trim(task_id) = ''
      or task_id like '%/%' or task_id like '%?%' or task_id like '%#%' or task_id like '% %') then
    signal sqlstate '38002' set message_text = 'task_id must be a task id returned by the agent.';
  end if;

  return aisqltkt.a2a_request('POST',
    aisqltkt.a2a_getbaseurl(base_url) concat '/tasks/' concat trim(task_id) concat ':cancel',
    '{}', api_key_);
end;
