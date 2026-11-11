export enum MessageType {
  REGISTER = 'register',
  REGISTER_ACK = 'register_ack',
  SESSION_START = 'session_start',
  STUDY_STATE = 'study_state',
  ABNORMAL_EVENT = 'abnormal_event',
  SESSION_PAUSE = 'session_pause',
  SESSION_RESUME = 'session_resume',
  SESSION_FINISH = 'session_finish',
  HEARTBEAT = 'heartbeat',
  HEARTBEAT_ACK = 'heartbeat_ack',
  SERVER_COMMAND = 'server_command',
  HEALTH_WARNING = 'health_warning',
  AI_REQUEST = 'ai_request',
  AI_RESPONSE = 'ai_response'
}
