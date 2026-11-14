import http from '@ohos.net.http';
import { BusinessError } from '@kit.BasicServicesKit';
import { DEEPSEEK_API_KEY } from './LocalAiConfig';

export class ServerAiService {
  private static readonly API_URL: string = 'https://api.deepseek.com/v1/chat/completions';
  private static readonly API_KEY: string = DEEPSEEK_API_KEY;

  static async callVisionDirect(prompt: string, jpegBase64: string): Promise<string> {
    if (prompt.length === 0 || jpegBase64.length === 0) {
      return 'err_empty_vision_input';
    }
    const requestJson: string = '{"model":"deepseek-flash","messages":[{"role":"user","content":['
      + '{"type":"text","text":' + JSON.stringify(prompt) + '},'
      + '{"type":"image_url","image_url":{"url":' + JSON.stringify('data:image/jpeg;base64,' + jpegBase64)
      + '}}]}],"thinking":{"type":"disabled"},"max_tokens":512,"response_format":{"type":"json_object"}}';
    return ServerAiService.httpPost(requestJson, true);
  }

  static async callDeepSeekDirect(prompt: string): Promise<string> {
    if (prompt === undefined || prompt === null) {
      return 'err_empty_prompt';
    }
    const requestJson: string = '{"model":"deepseek-chat","messages":[{"role":"user","content":"'
      + ServerAiService.escapeJson(prompt) + '"}],"max_tokens":200,"temperature":0.7}';
    return ServerAiService.httpPost(requestJson);
  }

  static async callDeepSeekWithMessagesDirect(messagesJson: string): Promise<string> {
    if (messagesJson === undefined || messagesJson === null) {
      return 'err_empty_messages';
    }
    const requestJson: string = '{"model":"deepseek-chat","messages":'
      + messagesJson + ',"max_tokens":200,"temperature":0.7}';
    return ServerAiService.httpPost(requestJson);
  }

  static buildMessagesJson(messages: string[][]): string {
    let result: string = '[';
    if (messages !== undefined && messages !== null) {
      for (let i = 0; i < messages.length; i++) {
        if (i > 0) {
          result += ',';
        }
        if (messages[i] !== undefined && messages[i] !== null && messages[i].length >= 2) {
          result += '{"role":"' + messages[i][0] + '","content":"' + ServerAiService.escapeJson(messages[i][1]) + '"}';
        }
      }
    }
    result += ']';
    return result;
  }

  private static escapeJson(str: string): string {
    if (str === undefined || str === null) {
      return '';
    }
    let result: string = '';
    for (let i = 0; i < str.length; i++) {
      const ch: string = str[i];
      if (ch === '"') {
        result += '\\"';
      } else if (ch === '\\') {
        result += '\\\\';
      } else if (ch === '\n') {
        result += '\\n';
      } else {
        result += ch;
      }
    }
    return result;
  }

  private static async httpPost(requestJson: string, vision: boolean = false): Promise<string> {
    if (ServerAiService.API_KEY === '' || ServerAiService.API_KEY === 'YOUR_API_KEY_HERE') {
      return 'err_missing_ai_api_key';
    }
    const httpRequest: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ' + ServerAiService.API_KEY
        },
        extraData: requestJson,
        connectTimeout: 15000,
        readTimeout: 30000
      };
      const response: http.HttpResponse = await httpRequest.request(ServerAiService.API_URL, options);
      if (vision) { console.info(`[FocusAI] HTTP status=${response.responseCode}`); }
      if (response.responseCode === 200 && response.result !== undefined && response.result !== null) {
        const rawResult: Object = response.result;
        let resultStr: string = '';
        if (typeof rawResult === 'string') {
          resultStr = rawResult as string;
        } else {
          resultStr = JSON.stringify(rawResult);
        }
        const parsed: Object = JSON.parse(resultStr);
        const parsedRecord: Record<string, Object> = parsed as Record<string, Object>;
        const choicesObj: Object = parsedRecord['choices'];
        if (choicesObj !== undefined && choicesObj !== null) {
          const choices: Object[] = choicesObj as Object[];
          if (choices.length > 0) {
            const first: Object = choices[0];
            if (first !== undefined && first !== null) {
              const firstRecord: Record<string, Object> = first as Record<string, Object>;
              const msg: Object = firstRecord['message'];
              if (msg !== undefined && msg !== null) {
                const msgRecord: Record<string, Object> = msg as Record<string, Object>;
                const content: Object = msgRecord['content'];
                if (content !== undefined && content !== null) {
                  return (content as string).trim();
                }
              }
            }
          }
        }
      }
      return 'http_' + response.responseCode;
    } catch (caught) {
      if (vision) {
        const error: BusinessError = caught as BusinessError;
        const code: string = error !== null && error !== undefined && typeof error.code === 'number' ? String(error.code) : 'unknown';
        console.warn(`[FocusAI] request or response parsing failed, code=${code}`);
        return 'err_request_' + code;
      }
      const _msg: string = String(caught);
      return 'err_' + _msg;
    } finally {
      httpRequest.destroy();
    }
  }
}

