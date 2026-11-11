#ifndef YUNLIAN_ACTUATOR_CONTROL_H
#define YUNLIAN_ACTUATOR_CONTROL_H
#include "main.h"
#include <stdint.h>
#include <stdbool.h>
#define FAN_GPIO_PORT GPIOB
#define FAN_GPIO_PIN GPIO_PIN_7
#define FAN_ON_LEVEL GPIO_PIN_SET
#define FAN_OFF_LEVEL GPIO_PIN_RESET
#define PUMP_GPIO_PORT GPIOB
#define PUMP_GPIO_PIN GPIO_PIN_8
#define PUMP_ON_LEVEL GPIO_PIN_SET
#define PUMP_OFF_LEVEL GPIO_PIN_RESET
#define LED_GPIO_PORT GPIOB
#define LED_GPIO_PIN GPIO_PIN_6
#define LED_ON_LEVEL GPIO_PIN_SET
#define LED_OFF_LEVEL GPIO_PIN_RESET
#define BEEP_GPIO_PORT GPIOB
#define BEEP_GPIO_PIN GPIO_PIN_5
void control_init(void);
void control_poll(void);
void control_safety_poll(void);
void control_gateway_seen(void);
void control_request_report(void);
bool control_apply(uint8_t device,uint8_t action,uint8_t brightness,uint8_t source,uint8_t token);
void control_fan(uint8_t on);
void control_pump(uint8_t on);
void control_led(uint8_t on,uint8_t brightness);
void control_beep(uint8_t on);
#endif
