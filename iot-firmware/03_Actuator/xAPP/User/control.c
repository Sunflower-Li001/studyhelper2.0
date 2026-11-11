#include "control.h"
#include "protocol.h"
#include "linkage_config.h"

static volatile uint32_t pump_started,last_gateway,revision;
static uint32_t last_report;
static volatile bool pump_running,pump_locked,gateway_seen,dirty;
static uint8_t last_pump_token;
static uint8_t read_on(GPIO_TypeDef *port,uint16_t pin,GPIO_PinState level){return HAL_GPIO_ReadPin(port,pin)==level?1u:0u;}
void control_fan(uint8_t on){HAL_GPIO_WritePin(FAN_GPIO_PORT,FAN_GPIO_PIN,on?FAN_ON_LEVEL:FAN_OFF_LEVEL);dirty=true;revision++;}
void control_led(uint8_t on,uint8_t brightness){(void)brightness;HAL_GPIO_WritePin(LED_GPIO_PORT,LED_GPIO_PIN,on?LED_ON_LEVEL:LED_OFF_LEVEL);dirty=true;revision++;}
void control_pump(uint8_t on){
    uint32_t mask=__get_PRIMASK();__disable_irq();
    /* Repeated ON packets never extend an existing pump run. */
    if(on && !pump_running)pump_started=HAL_GetTick();
    if(!on && pump_running)pump_locked=true;
    pump_running=on!=0;
    HAL_GPIO_WritePin(PUMP_GPIO_PORT,PUMP_GPIO_PIN,on?PUMP_ON_LEVEL:PUMP_OFF_LEVEL);dirty=true;revision++;
    __set_PRIMASK(mask);
}
void control_beep(uint8_t on){HAL_GPIO_WritePin(BEEP_GPIO_PORT,BEEP_GPIO_PIN,on?GPIO_PIN_SET:GPIO_PIN_RESET);}
void control_init(void){
    pump_running=false;pump_locked=false;gateway_seen=false;last_pump_token=0;last_report=HAL_GetTick();
    control_fan(0);control_led(0,0);control_pump(0);dirty=true;
}
void control_gateway_seen(void){last_gateway=HAL_GetTick();gateway_seen=true;}
void control_request_report(void){uint32_t mask=__get_PRIMASK();__disable_irq();dirty=true;revision++;__set_PRIMASK(mask);}
static bool apply_locked(uint8_t device,uint8_t action,uint8_t brightness,uint8_t source,uint8_t token){
    if(action>1 || source>CONTROL_REARM)return false;
    if(source==CONTROL_REARM){
        if(device!=DEV_PUMP || action!=0)return false;
        control_pump(0);pump_locked=false;return true;
    }
    switch(device){
    case DEV_FAN:control_fan(action);return true;
    case DEV_LED:control_led(action,brightness);return true;
    case DEV_PUMP:
        if(action && source==CONTROL_AUTO && pump_locked)return false;
        if(action && source==CONTROL_MANUAL && pump_locked && (!token || token==last_pump_token))return false;
        if(action){last_pump_token=token;if(source==CONTROL_MANUAL)pump_locked=false;}
        if(!action && source==CONTROL_MANUAL)pump_locked=true;
        control_pump(action);return true;
    default:return false;
    }
}
bool control_apply(uint8_t device,uint8_t action,uint8_t brightness,uint8_t source,uint8_t token){
    uint32_t mask=__get_PRIMASK();bool ok;__disable_irq();
    ok=apply_locked(device,action,brightness,source,token);__set_PRIMASK(mask);return ok;
}
/* Called from SysTick too; performs GPIO operations only, never radio/AT traffic. */
void control_safety_poll(void){
    uint32_t now=HAL_GetTick();
    if(pump_running && (uint32_t)(now-pump_started)>=PUMP_MAX_RUN_MS){control_pump(0);pump_locked=true;}
    if(gateway_seen && (uint32_t)(now-last_gateway)>=LINK_TIMEOUT_MS){
        if(pump_running)pump_locked=true;
        control_fan(0);control_led(0,0);control_pump(0);gateway_seen=false;
    }
}
void control_poll(void){
    uint32_t now=HAL_GetTick();control_safety_poll();
    if((dirty && (uint32_t)(now-last_report)>=150u) || (uint32_t)(now-last_report)>=STATE_REPORT_MS){
        /* Feedback is GPIO pad level, not measured water flow or motor speed. */
        uint32_t snapshot=revision;uint8_t p[4];p[0]=read_on(FAN_GPIO_PORT,FAN_GPIO_PIN,FAN_ON_LEVEL);
        p[1]=read_on(LED_GPIO_PORT,LED_GPIO_PIN,LED_ON_LEVEL);
        p[2]=read_on(PUMP_GPIO_PORT,PUMP_GPIO_PIN,PUMP_ON_LEVEL);p[3]=pump_locked?1:0;
        if(protocol_send_frame(ADDR_GATEWAY,ADDR_ACTUATOR_NODE,CMD_ACTUATOR_STATE,p,4)){uint32_t mask=__get_PRIMASK();__disable_irq();last_report=now;if(revision==snapshot)dirty=false;__set_PRIMASK(mask);}
    }
}
