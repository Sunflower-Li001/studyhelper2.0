/**
  * @file    protocol.c
  * @brief   协议解析与组包（纯软件实现，不依赖 LoRa 硬件地址）
  * @detail  自定义通信协议组包、异或校验、帧解析、应答发送、传感器上报
  *          支持传感器节点、执行器节点双类型帧解析与设备控制
  */
#include "protocol.h"
#include "uart_dma_fifo.h"
#include "main.h"
#include "control.h"
#include "lora_driver.h"
#include <string.h>
#include <stdio.h>

/**
 * @brief  计算数组数据异或校验和
 * @param  buf：待计算校验和的数据缓冲区
 * @param  len：参与计算的数据长度
 * @retval 一字节异或校验结果
 * @note   整段数据逐个字节异或，作为协议帧尾校验
 */
/* 计算异或校验和 */
static uint8_t calc_checksum(uint8_t *buf, uint8_t len)
{
	uint8_t chk = 0;

	// 逐字节异或累加
	for (uint8_t i = 0; i < len; i++) chk ^= buf[i];

	return chk;
}

/**
  * @brief 发送一帧数据（通过 LoRa 透传）
  * @param dest 目标地址（自定义协议地址）
  * @param src  源地址
  * @param cmd  命令字
  * @param data 数据域
  * @param len  数据长度
  * @note   协议帧格式：AA 55 + 目的地址 + 源地址 + 命令字 + 数据长度 + 数据域 + 异或校验
  */
void protocol_send_frame(uint8_t dest, uint8_t src, uint8_t cmd, uint8_t *data, uint8_t len)
{
	// 定义协议帧缓存，最大64字节
	uint8_t frame[64];
	if (len > 57 || (len && !data)) return;
	uint8_t idx = 0;

	// 帧头固定双字节
	frame[idx++] = 0xAA;
	frame[idx++] = 0x55;
	// 填充通信地址、命令、数据长度
	frame[idx++] = dest;
	frame[idx++] = src;
	frame[idx++] = cmd;
	frame[idx++] = len;

	// 拷贝业务数据域
	for (uint8_t i = 0; i < len; i++) frame[idx++] = data[i];

	// 计算并填充帧尾异或校验
	frame[idx] = calc_checksum(frame, idx);

	/*  LoRa 透传：直接发送完整协议帧，不加任何前缀 */
	lora_send_transparent(frame, idx + 1);
}

/**
 * @brief  通用应答帧发送接口
 * @param  dest：应答目标节点地址
 * @param  src：自身节点地址
 * @param  orig_cmd：接收到的原始命令字
 * @param  status：应答状态码（成功/失败/不支持）
 * @note   应答帧固定携带2字节数据：原命令字 + 状态码
 */
/* 发送应答帧 */
void protocol_send_ack(uint8_t dest, uint8_t src, uint8_t orig_cmd, uint8_t status)
{
	uint8_t data[2] = {orig_cmd, status};
	protocol_send_frame(dest, src, CMD_ACK, data, 2);
}

/**
 * @brief  传感器节点主动上报温湿度、光照数据
 * @note   将16位传感器数值拆分为高低字节存入协议数据域
 *         上报至网关地址，固定源地址为传感器节点
 */
/* 采集节点上报传感器数据 */
void protocol_send_sensor_data(void)
{
	uint16_t temp, humi, light;
	// 读取模拟/真实传感器数据
	if (!get_sensor_data(&temp, &humi, &light)) return;
	uint8_t data[6];

	// 温度拆分高低字节
	data[0] = temp >> 8;
	data[1] = temp & 0xFF;
	// 湿度拆分高低字节
	data[2] = humi >> 8;
	data[3] = humi & 0xFF;
	// 光照拆分高低字节
	data[4] = light >> 8;
	data[5] = light & 0xFF;

	// 组包上报：目标网关、源传感器节点、传感器数据命令
	protocol_send_frame(ADDR_GATEWAY, ADDR_SENSOR_NODE, CMD_SENSOR_DATA, data, 6);
}

/**
  * @brief 从 FIFO 中解析协议帧（状态机方式）
  * @note  只根据自定义协议中的 dest 字段判断是否发给本节点或广播
  *        采用串口DMA FIFO轮询读取，状态机逐字节解析帧结构
  *        增加超时重置机制，防止残留数据导致解析错位
  */
void protocol_parse_from_fifo(void)
{
	// 协议解析状态枚举
	static enum {
		STATE_HEAD1,    // 等待帧头第一字节 0xAA
		STATE_HEAD2,    // 等待帧头第二字节 0x55
		STATE_DEST,     // 解析目的地址
		STATE_SRC,      // 解析源地址
		STATE_CMD,      // 解析命令字
		STATE_LEN,      // 解析数据域长度
		STATE_DATA,     // 接收协议数据域
		STATE_CHECKSUM  // 接收并校验帧尾校验和
	} state = STATE_HEAD1;

	static uint8_t rx_buf[64];   // 协议帧接收缓存（完整帧，包括帧头）
	static uint8_t idx;          // 当前缓存索引
	static uint8_t data_len;     // 数据域长度
	static uint32_t last_byte_time = 0; // 上次收到字节的时间戳
	uint8_t byte;

	while (uart_dma_fifo_available()) {
		if (!uart_dma_fifo_read_byte(&byte)) break;

		last_byte_time = HAL_GetTick();

		switch (state) {
		case STATE_HEAD1:
			if (byte == 0xAA) {
				// 将帧头第一字节存入缓存
				rx_buf[0] = byte;
				idx = 1;
				state = STATE_HEAD2;
			}

			break;

		case STATE_HEAD2:
			if (byte == 0x55) {
				// 将帧头第二字节存入缓存
				rx_buf[idx++] = byte;
				state = STATE_DEST;
			}
			else {
				// 第二个帧头错误，完全重置
				state = STATE_HEAD1;
				idx = 0;
			}

			break;

		case STATE_DEST:
			rx_buf[idx++] = byte;
			state = STATE_SRC;
			break;

		case STATE_SRC:
			rx_buf[idx++] = byte;
			state = STATE_CMD;
			break;

		case STATE_CMD:
			rx_buf[idx++] = byte;
			state = STATE_LEN;
			break;

		case STATE_LEN:
			if (byte > 57) { state = STATE_HEAD1; idx = 0; break; }
			data_len = byte;
			rx_buf[idx++] = byte;
			state = (data_len == 0) ? STATE_CHECKSUM : STATE_DATA;
			break;

		case STATE_DATA:
			rx_buf[idx++] = byte;

			if (idx == 6 + data_len) { // 注意：此时 idx 已经包含了 AA 55 和各字段
				state = STATE_CHECKSUM;
			}

			break;

		case STATE_CHECKSUM: {
			uint8_t recv_crc = byte;
			// 计算校验和的范围是从 rx_buf[0] 到 rx_buf[idx-1]（即除校验和外的所有字节）
			uint8_t calc_crc = calc_checksum(rx_buf, idx);

			if (recv_crc == calc_crc) {
				// 解析各字段，注意 rx_buf[0]=0xAA, rx_buf[1]=0x55
				uint8_t dest = rx_buf[2];
				uint8_t src  = rx_buf[3];
				uint8_t cmd  = rx_buf[4];
				uint8_t len  = rx_buf[5];
				uint8_t *data = &rx_buf[6];

				// 根据节点类型进行业务处理（以下保持原有逻辑不变）
				#if defined(NODE_TYPE_SENSOR)

				//if (dest == ADDR_SENSOR_NODE || dest == ADDR_GATEWAY) {
				if (dest == ADDR_SENSOR_NODE && src == ADDR_GATEWAY) {

					// 完整帧长度 = idx + 1（因为校验和还没有存入 rx_buf）
					printf("RX frame (%d bytes): ", idx + 1);

					for (uint8_t i = 0; i < idx; i++) printf("%02X ", rx_buf[i]);

					printf("%02X\r\n", recv_crc);

					if (cmd == CMD_REQUEST_DATA) {
						protocol_send_sensor_data();
						//HAL_Delay(5);
						//protocol_send_ack(src, ADDR_SENSOR_NODE, cmd, ACK_SUCCESS);
					}
					else if (cmd == CMD_CONFIG) {
						//protocol_send_ack(src, ADDR_SENSOR_NODE, cmd, ACK_SUCCESS);
					}
					else {
						//protocol_send_ack(src, ADDR_SENSOR_NODE, cmd, ACK_UNSUPPORTED);
					}
				}

				#elif defined(NODE_TYPE_ACTUATOR)

				if (dest == ADDR_ACTUATOR_NODE || dest == ADDR_GATEWAY) {
					if (cmd == CMD_CONTROL) {
						if (len >= 2) {
							uint8_t dev_type = data[0];
							uint8_t action = data[1];
							uint8_t brightness = (len >= 3) ? data[2] : (action ? 100 : 0);

							switch (dev_type) {
							case DEV_FAN:
								control_fan(action);
								break;

							case DEV_PUMP:
								control_pump(action);
								break;

							case DEV_LED:
								control_led(action, brightness);
								break;

							default:
								protocol_send_ack(src, ADDR_ACTUATOR_NODE, cmd, ACK_FAIL);
								goto ack_sent;
							}

							protocol_send_ack(src, ADDR_ACTUATOR_NODE, cmd, ACK_SUCCESS);
						}
						else {
							protocol_send_ack(src, ADDR_ACTUATOR_NODE, cmd, ACK_FAIL);
						}
					}
					else if (cmd == CMD_REQUEST_DATA) {
						protocol_send_ack(src, ADDR_ACTUATOR_NODE, cmd, ACK_SUCCESS);
					}
					else if (cmd == CMD_CONFIG) {
						protocol_send_ack(src, ADDR_ACTUATOR_NODE, cmd, ACK_SUCCESS);
					}
					else {
						protocol_send_ack(src, ADDR_ACTUATOR_NODE, cmd, ACK_UNSUPPORTED);
					}
				}

ack_sent: ;
				#endif
			}
			else {
				printf("CRC mismatch: calc=0x%02X, recv=0x%02X\r\n", calc_crc, recv_crc);
			}

			// 重置状态机
			state = STATE_HEAD1;
			idx = 0;
			break;
		}

		default:
			state = STATE_HEAD1;
			idx = 0;
			break;
		}
	}

	// 超时重置：若状态机不在 HEAD1 且超过 100ms 未收到新字节，强制复位
	if (state != STATE_HEAD1 && (HAL_GetTick() - last_byte_time) > 100) {
		printf("Protocol timeout, force reset state\r\n");
		state = STATE_HEAD1;
		idx = 0;
	}
}
