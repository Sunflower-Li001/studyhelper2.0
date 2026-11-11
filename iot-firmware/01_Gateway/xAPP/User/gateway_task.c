#include "gateway_task.h"
#include "esp8266_driver.h"
#include "protocol.h"
#include "led_indicator.h"
#include "linkage_config.h"
#include "main.h"
#include <stdio.h>
#include <string.h>
#include <ctype.h>

#define STATE_TOPIC "gateway/state"
enum {FAN_INDEX,LED_INDEX,PUMP_INDEX};
static const uint8_t device_ids[3]={DEV_FAN,DEV_LED,DEV_PUMP};
static uint8_t reported[3],pump_lock,manual_mask;
static uint8_t targets[3],target_source[3],pending[3],manual_target[3],send_cursor;
static uint8_t command_token[3];
static uint32_t manual_started[3],last_attempt[3];
static uint32_t last_sensor,last_state,last_query,last_heartbeat,last_publish,last_state_publish,last_reconnect;
static bool sensor_valid,state_valid,network_up,sensor_dirty,state_dirty;
static int16_t temperature;
static uint16_t humidity,illuminance;
static unsigned publish_failures;

static bool state_fresh(uint32_t now){return state_valid && (uint32_t)(now-last_state)<LINK_TIMEOUT_MS;}
static void set_target(unsigned i,uint8_t action,uint8_t source){
    if(targets[i]!=action || target_source[i]!=source){if(++command_token[i]==0)command_token[i]=1;}
    targets[i]=action;target_source[i]=source;
    pending[i]=!state_valid || reported[i]!=action || (source==CONTROL_REARM && pump_lock);
}
static void automatic_control(uint32_t now){
    unsigned i;
    for(i=0;i<3;i++)if((manual_mask&(1u<<i)) && (uint32_t)(now-manual_started[i])>=MANUAL_HOLD_MS){manual_mask&=(uint8_t)~(1u<<i);state_dirty=true;}
    if((manual_mask&(1u<<PUMP_INDEX)) && (uint32_t)(now-manual_started[PUMP_INDEX])>=PUMP_MAX_RUN_MS)manual_target[PUMP_INDEX]=0;
    if(!state_fresh(now)){
        manual_mask=0;
        for(i=0;i<3;i++)set_target(i,0,CONTROL_AUTO);
        return;
    }
    for(i=0;i<3;i++){
        uint8_t next=reported[i],source=CONTROL_AUTO;
        if(manual_mask&(1u<<i)){next=manual_target[i];source=CONTROL_MANUAL;}
        else if(!sensor_valid || (uint32_t)(now-last_sensor)>=SENSOR_TIMEOUT_MS)next=0;
        else if(i==FAN_INDEX){
            if(temperature>=FAN_TEMP_ON_X10 || humidity>=FAN_HUMI_ON_X10)next=1;
            else if(temperature<=FAN_TEMP_OFF_X10 && humidity<=FAN_HUMI_OFF_X10)next=0;
        }else if(i==LED_INDEX){
            if(illuminance<LIGHT_ON_LUX)next=1;
            else if(illuminance>LIGHT_OFF_LUX)next=0;
        }else{
#if PUMP_AIR_DEMO_ENABLE
            if(humidity>PUMP_HUMI_OFF_X10){next=0;if(pump_lock)source=CONTROL_REARM;}
            else if(humidity<PUMP_HUMI_ON_X10 && !pump_lock)next=1;
            if(pump_lock)next=0;
#else
            next=0;
#endif
        }
        set_target(i,next,source);
    }
}
static bool send_pending(uint32_t now){
    unsigned n;
    for(n=0;n<3;n++){
        unsigned i=(send_cursor+n)%3;
        if(pending[i] && (uint32_t)(now-last_attempt[i])>=CONTROL_RETRY_MS){
            uint8_t data[5];data[0]=device_ids[i];data[1]=targets[i];data[2]=targets[i]?100:0;data[3]=target_source[i];data[4]=command_token[i];
            last_attempt[i]=now;send_cursor=(uint8_t)((i+1)%3);
            return protocol_send_frame(ADDR_ACTUATOR_NODE,ADDR_GATEWAY,CMD_CONTROL,data,5);
        }
    }
    return false;
}
void gateway_on_sensor_data(uint8_t *p,uint8_t len){
    int16_t t;uint16_t h;
    if(len!=6)return;
    t=(int16_t)(((uint16_t)p[0]<<8)|p[1]);h=(uint16_t)(((uint16_t)p[2]<<8)|p[3]);
    if(t < -500 || t > 1000 || h>1000)return;
    temperature=t;humidity=h;illuminance=(uint16_t)(((uint16_t)p[4]<<8)|p[5]);
    sensor_valid=true;last_sensor=HAL_GetTick();sensor_dirty=true;led_set_color(LED_SENSOR_NODE,true);
}
void gateway_on_actuator_state(uint8_t *p,uint8_t len){
    unsigned i;if(len!=4)return;
    for(i=0;i<4;i++)if(p[i]>1)return;
    for(i=0;i<3;i++)reported[i]=p[i];pump_lock=p[3];state_valid=true;last_state=HAL_GetTick();state_dirty=true;
    led_set_color(LED_ACTUATOR_NODE,true);
}
void gateway_on_actuator_heartbeat(void){/* Only a full GPIO report confirms device states. */}
void gateway_on_ack(uint8_t cmd,uint8_t status){(void)cmd;(void)status;}

static void skip_space(const char **p){while(isspace((unsigned char)**p))++*p;}
static bool word(const char **p,char *out,unsigned cap){
    unsigned n=0;skip_space(p);if(*(*p)++!='"')return false;
    while(**p && **p!='"'){if(**p=='\\' || n+1>=cap || (unsigned char)**p<32)return false;out[n++]=*(*p)++;}
    if(**p!='"')return false;++*p;out[n]=0;return true;
}
/* Strict small JSON object; accepts whitespace/key order, rejects duplicates and invalid actions. */
static bool parse_control(const char *p,unsigned *index,uint8_t *action,bool *resume){
    char key[12],device[8]={0},mode[8]={0};unsigned seen=0;
    skip_space(&p);if(*p++!='{')return false;
    for(;;){
        unsigned bit;
        if(!word(&p,key,sizeof(key)))return false;skip_space(&p);if(*p++!=':')return false;skip_space(&p);
        if(!strcmp(key,"device")){bit=1;if(!word(&p,device,sizeof(device)))return false;}
        else if(!strcmp(key,"action")){bit=2;if(*p!='0' && *p!='1')return false;*action=(uint8_t)(*p++-'0');}
        else if(!strcmp(key,"mode")){bit=4;if(!word(&p,mode,sizeof(mode)))return false;}
        else return false;
        if(seen&bit)return false;seen|=bit;skip_space(&p);
        if(*p=='}'){p++;break;}if(*p++!=',')return false;
    }
    skip_space(&p);if(*p)return false;
    *resume=seen==5 && !strcmp(device,"all") && !strcmp(mode,"auto");
    if(*resume)return true;
    if(seen!=3)return false;
    if(!strcmp(device,"fan"))*index=FAN_INDEX;
    else if(!strcmp(device,"led"))*index=LED_INDEX;
    else if(!strcmp(device,"pump"))*index=PUMP_INDEX;
    else return false;
    return true;
}
static void receive_control(const char *payload,uint32_t now){
    unsigned i=0;uint8_t action=0;bool resume=false;
    if(!parse_control(payload,&i,&action,&resume)){printf("[LINK] Invalid control JSON\r\n");return;}
    if(resume){manual_mask=0;memset(pending,0,sizeof(pending));state_dirty=true;return;}
    if(action && !state_fresh(now)){printf("[LINK] Start rejected: no fresh actuator report\r\n");return;}
    manual_mask|=(uint8_t)(1u<<i);manual_started[i]=now;manual_target[i]=action;
    if(++command_token[i]==0)command_token[i]=1;
    last_attempt[i]=now-CONTROL_RETRY_MS;set_target(i,action,CONTROL_MANUAL);state_dirty=true;
}
static bool network_connect(void){
    bool ok=esp8266_init() && esp8266_connect_wifi() && esp8266_mqtt_connect() && esp8266_mqtt_subscribe(MQTT_SUB_TOPIC,0);
    led_set_color(LED_NETWORK,ok);state_dirty=true;sensor_dirty=sensor_valid;publish_failures=0;return ok;
}
static void published(bool ok){
    if(ok)publish_failures=0;
    else if(++publish_failures>=3){network_up=false;last_reconnect=HAL_GetTick();led_set_color(LED_NETWORK,false);}
}
static bool publish_state(uint32_t now){
    char json[160];bool online=state_fresh(now);
    snprintf(json,sizeof(json),"{\"fan\":%s,\"led\":%s,\"pump\":%s,\"online\":%s,\"manual\":%u,\"pumpLockout\":%s,\"policy\":1}",
        online?(reported[0]?"true":"false"):"null",online?(reported[1]?"true":"false"):"null",online?(reported[2]?"true":"false"):"null",
        online?"true":"false",online?(unsigned)manual_mask:0u,online&&pump_lock?"true":"false");
    return esp8266_mqtt_publish(STATE_TOPIC,json,0);
}
bool gateway_task_init(void){
    unsigned i;uint32_t now=HAL_GetTick();
    for(i=0;i<3;i++)last_attempt[i]=now-CONTROL_RETRY_MS;
    last_publish=now;last_reconnect=now;
    network_up=network_connect();now=HAL_GetTick();last_reconnect=now;
    last_query=now-2500u;last_heartbeat=now-5000u;
    printf("[LINK] Gateway policy v1, network=%u\r\n",network_up?1u:0u);
    /* Keep local control running even when the Internet is unavailable. */
    return true;
}
void gateway_task_poll(void){
    uint32_t now=HAL_GetTick();char topic[64],payload[96];bool radio_used;
    if(state_valid && !state_fresh(now)){
        state_valid=false;manual_mask=0;memset(pending,0,sizeof(pending));state_dirty=true;led_set_color(LED_ACTUATOR_NODE,false);
    }
    if(sensor_valid && (uint32_t)(now-last_sensor)>=SENSOR_TIMEOUT_MS)led_set_color(LED_SENSOR_NODE,false);
    if(network_up && esp8266_mqtt_check_message(topic,payload,sizeof(payload)) && !strcmp(topic,MQTT_SUB_TOPIC))receive_control(payload,now);
    automatic_control(now);radio_used=send_pending(now);
    if(!radio_used && (uint32_t)(now-last_heartbeat)>=5000u && protocol_send_frame(ADDR_ACTUATOR_NODE,ADDR_GATEWAY,CMD_HEARTBEAT,0,0)){last_heartbeat=now;radio_used=true;}
    if(!radio_used && (uint32_t)(now-last_query)>=5000u && protocol_send_frame(ADDR_SENSOR_NODE,ADDR_GATEWAY,CMD_REQUEST_DATA,0,0))last_query=now;
    if(!network_up){if((uint32_t)(now-last_reconnect)>=10000u){network_up=network_connect();last_reconnect=HAL_GetTick();}return;}
    /* Space network writes so a failed publish cannot stall the local loop on every iteration. */
    if((uint32_t)(now-last_publish)<1000u)return;
    if(state_dirty || (uint32_t)(now-last_state_publish)>=STATE_REPORT_MS){
        bool ok=publish_state(now);last_publish=HAL_GetTick();if(ok){state_dirty=false;last_state_publish=last_publish;}published(ok);
    }else if(sensor_dirty){
        char json[96];bool ok;
        snprintf(json,sizeof(json),"{\"temp\":%.1f,\"humi\":%.1f,\"light\":%u}",temperature/10.0,humidity/10.0,(unsigned)illuminance);
        ok=esp8266_mqtt_publish(MQTT_PUB_TOPIC,json,0);last_publish=HAL_GetTick();if(ok)sensor_dirty=false;published(ok);
    }
}
