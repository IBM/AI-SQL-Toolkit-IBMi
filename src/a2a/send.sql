-- ## A2A main functionality
--
-- #### **Function:** `a2a_send_message_json_v1`
--
-- **Description:** Sends a message to an A2A agent (`POST /message:send`) and returns the agent's
-- complete JSON response. The response is either `{"task": {...}}` or `{"message": {...}}`. Use this
-- function when you need the task id, the context id or the task state, for example to continue a
-- conversation or to poll a long-running task.
--
-- **Input parameters:**
-- - `PROMPT` (required): The text to send to the agent.
-- - `options` (optional): JSON object containing optional parameters:
--   - `context_id`: The context to continue. Use the `contextId` from an earlier response.
--   - `task_id`: The task to continue, for example when the agent asked for more input. Use the
--     `id` from an earlier response.
--   - `return_immediately`: `true` to return as soon as the agent has accepted the task, instead of
--     waiting for it to finish. Poll the task with `a2a_get_task_v1`. Default `false`.
--   - `history_length`: The number of recent messages of the task's history to return.
-- - `api_key_` (optional): API key for authentication. If not provided, uses the configured key.
-- - `base_url` (optional): Base URL of the agent. If not provided, uses the configured URL.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The agent's JSON response. Signals SQLSTATE `38002` if the agent answers with an HTTP error.
create or replace function aisqltkt.a2a_send_message_json_v1(
  prompt varchar(32000) ccsid 1208,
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
  declare req_body clob(2G) ccsid 1208;
  declare context_id varchar(200) ccsid 1208;
  declare task_id varchar(200) ccsid 1208;
  declare return_immediately varchar(5) ccsid 1208 default NULL;
  declare history_length integer;

  set context_id = json_value(options, 'lax $.context_id');
  set task_id = json_value(options, 'lax $.task_id');
  if (lower(json_value(options, 'lax $.return_immediately')) = 'true') then
    set return_immediately = 'true';
  end if;
  set history_length = json_value(options, 'lax $.history_length');

  -- Fields that were not given are left out of the request
  set req_body = json_object(
    'message': json_object(
      'messageId': hex(qsys2.generate_unique()),
      'role': 'ROLE_USER',
      'parts': json_array(json_object('text': prompt)),
      'contextId': context_id,
      'taskId': task_id
      absent on null
    ),
    'configuration': json_object(
      'returnImmediately': return_immediately format json,
      'historyLength': history_length
      absent on null
    )
  );

  return aisqltkt.a2a_request('POST', aisqltkt.a2a_getbaseurl(base_url) concat '/message:send', req_body, api_key_);
end;

-- #### **Function:** `a2a_send_message_v1`
--
-- **Description:** Sends a message to an A2A agent and returns the agent's reply as text. The reply is
-- the text of the task's artifacts, or the agent's status message if there are none (for example when
-- the agent needs more input or the task failed), or the text of a direct message.
--
-- **Input parameters:**
-- - `PROMPT` (required): The text to send to the agent.
-- - `options` (optional): JSON object containing optional parameters. See
--   `a2a_send_message_json_v1`.
-- - `api_key_` (optional): API key for authentication. If not provided, uses the configured key.
-- - `base_url` (optional): Base URL of the agent. If not provided, uses the configured URL.
--
-- **Return type:**
-- - `clob(2G) ccsid 1208`
--
-- **Return value:**
-- - The agent's reply. If the response has no text, for example because the task was accepted with
--   `return_immediately`, the complete JSON response is returned instead.
create or replace function aisqltkt.a2a_send_message_v1(
  prompt varchar(32000) ccsid 1208,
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
  declare response_message clob(2G) ccsid 1208;
  declare response_text clob(2G) ccsid 1208;

  set response_message = aisqltkt.a2a_send_message_json_v1(prompt, options, api_key_, base_url);
  set response_text = aisqltkt.a2a_response_text_v1(response_message);

  -- If the response has no text, return the entire JSON response as a fallback
  if (response_text is null) then
    call systools.lprintf('a2a_send_message_v1: no text in the response, returning full response');
    return response_message;
  end if;

  return response_text;
end;
