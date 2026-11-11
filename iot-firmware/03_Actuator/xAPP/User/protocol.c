#include "protocol.h"
#include "main.h"
#include "uart_dma_fifo.h"
#include "lora_driver.h"
#if NODE_ROLE == NODE_ROLE_ACTUATOR
#include "control.h"
#endif
#include <string.h>

static uint8_t checksum(const uint8_t *p,uint8_t n){uint8_t v=0;while(n--)v^=*p++;return v;}
bool protocol_send_frame(uint8_t dest,uint8_t src,uint8_t cmd,uint8_t *data,uint8_t len){
    uint8_t frame[39];
    if(len>32 || (len && !data))return false;
    frame[0]=0xAA;frame[1]=0x55;frame[2]=dest;frame[3]=src;frame[4]=cmd;frame[5]=len;
    if(len)memcpy(frame+6,data,len);
    frame[6+len]=checksum(frame,(uint8_t)(6+len));
    return lora_send_transparent(frame,(uint16_t)(7+len));
}
void protocol_send_ack(uint8_t dest,uint8_t src,uint8_t cmd,uint8_t status){
    uint8_t data[2];data[0]=cmd;data[1]=status;
    (void)protocol_send_frame(dest,src,CMD_ACK,data,2);
}
static void dispatch(uint8_t dest,uint8_t src,uint8_t cmd,uint8_t *p,uint8_t len){
#if NODE_ROLE == NODE_ROLE_GATEWAY
    if(dest!=ADDR_GATEWAY)return;
    if(src==ADDR_SENSOR_NODE && cmd==CMD_SENSOR_DATA && len==6)gateway_on_sensor_data(p,len);
    if(src!=ADDR_ACTUATOR_NODE)return;
    if(cmd==CMD_ACTUATOR_STATE && len==4)gateway_on_actuator_state(p,len);
    else if(cmd==CMD_HEARTBEAT && len==0)gateway_on_actuator_heartbeat();
    else if(cmd==CMD_ACK && len==2)gateway_on_ack(p[0],p[1]);
#else
    if(dest!=ADDR_ACTUATOR_NODE || src!=ADDR_GATEWAY)return;
    control_gateway_seen();
    if(cmd==CMD_CONTROL){
        uint8_t status=ACK_FAIL;
        if(len>=2 && len<=5)status=control_apply(p[0],p[1],len>=3?p[2]:100,len>=4?p[3]:0,len==5?p[4]:0)?ACK_SUCCESS:ACK_FAIL;
        protocol_send_ack(ADDR_GATEWAY,ADDR_ACTUATOR_NODE,cmd,status);
        control_request_report();
    }else if(cmd==CMD_HEARTBEAT && len==0){
        (void)protocol_send_frame(ADDR_GATEWAY,ADDR_ACTUATOR_NODE,CMD_HEARTBEAT,0,0);
        control_request_report();
    }else if(cmd==CMD_REQUEST_DATA && len==0)control_request_report();
    else protocol_send_ack(ADDR_GATEWAY,ADDR_ACTUATOR_NODE,cmd,ACK_UNSUPPORTED);
#endif
}
void protocol_parse_from_fifo(void){
    static uint8_t frame[39],count=0,needed=0;
    static uint32_t last_byte=0;
    uint8_t byte;
    if(count && (uint32_t)(HAL_GetTick()-last_byte)>100u){count=0;needed=0;}
#if NODE_ROLE == NODE_ROLE_GATEWAY
    while(uart2_fifo_read_byte(&byte)){
#else
    while(uart_dma_fifo_read_byte(&byte)){
#endif
        last_byte=HAL_GetTick();
        if(!count){if(byte==0xAA)frame[count++]=byte;continue;}
        if(count==1){if(byte==0x55)frame[count++]=byte;else count=byte==0xAA?1:0;continue;}
        frame[count++]=byte;
        if(count==6){if(frame[5]>32){count=0;needed=0;continue;}needed=(uint8_t)(7+frame[5]);}
        if(needed && count==needed){
            if(checksum(frame,(uint8_t)(count-1))==frame[count-1])dispatch(frame[2],frame[3],frame[4],frame+6,frame[5]);
            count=0;needed=0;
        }
    }
}
