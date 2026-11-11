#ifndef YUNLIAN_PROTOCOL_H
#define YUNLIAN_PROTOCOL_H
#include <stdint.h>
#include <stdbool.h>
/* NODE_ROLE is set to the physical board role in each delivered project. */
#define NODE_ROLE_GATEWAY  1
#define NODE_ROLE_ACTUATOR 2
#ifndef NODE_ROLE
#define NODE_ROLE NODE_ROLE_ACTUATOR
#endif
#define ADDR_GATEWAY       0x00
#define ADDR_SENSOR_NODE   0x01
#define ADDR_ACTUATOR_NODE 0x02
#define CMD_SENSOR_DATA    0x01
#define CMD_CONTROL        0x02
#define CMD_REQUEST_DATA   0x03
#define CMD_CONFIG         0x04
#define CMD_ACK            0x05
#define CMD_HEARTBEAT      0x06
#define CMD_ACTUATOR_STATE 0x07
#define DEV_FAN            0x01
#define DEV_PUMP           0x02
#define DEV_LED            0x03
#define ACK_SUCCESS        0
#define ACK_FAIL           1
#define ACK_UNSUPPORTED    2
bool protocol_send_frame(uint8_t dest,uint8_t src,uint8_t cmd,uint8_t *data,uint8_t len);
void protocol_send_ack(uint8_t dest,uint8_t src,uint8_t cmd,uint8_t status);
void protocol_parse_from_fifo(void);
#if NODE_ROLE == NODE_ROLE_GATEWAY
void gateway_on_sensor_data(uint8_t *data,uint8_t len);
void gateway_on_actuator_state(uint8_t *data,uint8_t len);
void gateway_on_actuator_heartbeat(void);
void gateway_on_ack(uint8_t cmd,uint8_t status);
#endif
#endif
