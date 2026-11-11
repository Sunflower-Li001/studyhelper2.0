#include "esp8266_driver.h"
#include "main.h"
#include "protocol.h"
#include "uart_dma_fifo.h"
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

extern UART_HandleTypeDef huart3;
static char line[256];static unsigned line_len;static bool overflow;
typedef struct {char topic[64],payload[96];} mqtt_message_t;
static mqtt_message_t messages[3];static unsigned queue_head,queue_size;

/* Preserve asynchronous controls even while an AT command is waiting for OK. */
static void queue_message(const char *s){
    const char *start,*end,*payload;char *length_end;unsigned topic_len;unsigned long length;
    if(strncmp(s,"+MQTTSUBRECV:0,\"",16))return;
    start=s+16;end=strchr(start,'"');if(!end || end[1]!=',')return;
    topic_len=(unsigned)(end-start);if(!topic_len || topic_len>=64)return;
    length=strtoul(end+2,&length_end,10);if(length_end==end+2 || *length_end!=',' || length>=96)return;
    payload=length_end+1;
    if(strlen(payload)<length || (payload[length] && strcmp(payload+length,"\r\n") && strcmp(payload+length,"\n")))return;
    if(queue_size<3){
        mqtt_message_t *m=&messages[(queue_head+queue_size)%3];
        memcpy(m->topic,start,topic_len);m->topic[topic_len]=0;
        memcpy(m->payload,payload,length);m->payload[length]=0;queue_size++;
    }
}
static bool read_line(void){
    uint8_t c;
    while(uart3_fifo_read_byte(&c)){
        if(c=='\n'){
            if(overflow){overflow=false;line_len=0;continue;}
            if(line_len<sizeof(line)-1)line[line_len++]='\n';
            line[line_len]=0;line_len=0;return true;
        }
        if(!overflow){if(line_len<sizeof(line)-2)line[line_len++]=(char)c;else overflow=true;}
    }
    return false;
}
static bool esp_send_cmd(const char *cmd,const char *expected,uint32_t timeout){
    char output[258];uint32_t started;int n;
    while(read_line())queue_message(line);
    if(!cmd || strlen(cmd)>=254)return false;
    n=snprintf(output,sizeof(output),"%s\r\n",cmd);
    if(n<0 || (unsigned)n>=sizeof(output) || HAL_UART_Transmit(&huart3,(uint8_t*)output,(uint16_t)n,100)!=HAL_OK)return false;
    started=HAL_GetTick();
    while((uint32_t)(HAL_GetTick()-started)<timeout){
        while(read_line()){
            if(!strncmp(line,"+MQTTSUBRECV:",13)){queue_message(line);continue;}
            if(!strcmp(line,"ERROR\r\n") || !strcmp(line,"FAIL\r\n"))return false;
            if(strstr(line,expected))return true;
        }
        protocol_parse_from_fifo();HAL_Delay(1);
    }
    return false;
}
static bool escape_at(const char *src,char *out,unsigned cap){
    unsigned n=0;
    if(!src)return false;
    while(*src){
        unsigned char c=(unsigned char)*src++;
        if(c<32)return false;
        if(c=='"' || c==',' || c=='\\'){if(n+2>=cap)return false;out[n++]='\\';}
        else if(n+1>=cap)return false;
        out[n++]=(char)c;
    }
    out[n]=0;return true;
}
bool esp8266_init(void){
    HAL_Delay(500);
    return esp_send_cmd("AT","OK",2000) && esp_send_cmd("ATE0","OK",1000) && esp_send_cmd("AT+CWMODE=1","OK",1000);
}
bool esp8266_connect_wifi(void){
    char ssid[96],password[132],cmd[256];int n;
    if(!escape_at(WIFI_SSID,ssid,sizeof(ssid)) || !escape_at(WIFI_PASSWORD,password,sizeof(password)))return false;
    n=snprintf(cmd,sizeof(cmd),"AT+CWJAP=\"%s\",\"%s\"",ssid,password);
    return n>0 && n<256 && esp_send_cmd(cmd,"OK",15000);
}
bool esp8266_mqtt_connect(void){
    char id[96],user[96],password[132],cmd[256];int n;
    queue_head=queue_size=0;
    (void)esp_send_cmd("AT+MQTTCLEAN=0","OK",1000);
    if(!escape_at(MQTT_CLIENT_ID,id,sizeof(id)) || !escape_at(MQTT_USER,user,sizeof(user)) || !escape_at(MQTT_PASSWORD,password,sizeof(password)))return false;
    n=snprintf(cmd,sizeof(cmd),"AT+MQTTUSERCFG=0,1,\"%s\",\"%s\",\"%s\",0,0,\"\"",id,user,password);
    if(n<0 || n>=256 || !esp_send_cmd(cmd,"OK",2000))return false;
    n=snprintf(cmd,sizeof(cmd),"AT+MQTTCONN=0,\"%s\",%d,0",MQTT_BROKER,MQTT_PORT);
    return n>0 && n<256 && esp_send_cmd(cmd,"+MQTTCONNECTED:",5000);
}
bool esp8266_mqtt_publish(const char *topic,const char *payload,int qos){
    char escaped[256],safe_topic[96],cmd[256];int n;
    if(qos<0 || qos>2 || !escape_at(topic,safe_topic,sizeof(safe_topic)) || !escape_at(payload,escaped,sizeof(escaped)))return false;
    n=snprintf(cmd,sizeof(cmd),"AT+MQTTPUB=0,\"%s\",\"%s\",%d,0",safe_topic,escaped,qos);
    return n>0 && n<254 && esp_send_cmd(cmd,"OK",3000);
}
bool esp8266_mqtt_subscribe(const char *topic,int qos){
    char escaped[128],cmd[180];int n;
    if(qos<0 || qos>2 || !escape_at(topic,escaped,sizeof(escaped)))return false;
    n=snprintf(cmd,sizeof(cmd),"AT+MQTTSUB=0,\"%s\",%d",escaped,qos);
    return n>0 && (unsigned)n<sizeof(cmd) && esp_send_cmd(cmd,"OK",3000);
}
bool esp8266_mqtt_check_message(char *topic,char *payload,uint16_t capacity){
    mqtt_message_t *m;
    while(read_line())queue_message(line);
    if(!queue_size || capacity<64)return false;
    m=&messages[queue_head];
    if(strlen(m->payload)>=capacity){queue_head=(queue_head+1)%3;queue_size--;return false;}
    strcpy(topic,m->topic);strcpy(payload,m->payload);queue_head=(queue_head+1)%3;queue_size--;return true;
}
bool esp8266_is_mqtt_connected(void){return esp_send_cmd("AT+MQTTCONN?","+MQTTCONN:0,4,",2000);}
void esp8266_soft_reset(void){(void)esp_send_cmd("AT+RST","ready",5000);queue_size=queue_head=0;}
void esp8266_hardware_reset(void){
    HAL_GPIO_WritePin(ESP_RST_PORT,ESP_RST_PIN,GPIO_PIN_RESET);HAL_Delay(100);
    HAL_GPIO_WritePin(ESP_RST_PORT,ESP_RST_PIN,GPIO_PIN_SET);HAL_Delay(3000);
    line_len=queue_head=queue_size=0;overflow=false;
}
