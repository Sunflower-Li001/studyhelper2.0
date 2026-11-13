/**
  * @file    lora_driver.c
  * @brief   LoRa 模块驱动实现（纯透传模式）
  * @detail  提供LoRa模块GPIO初始化、模式切换、AT指令配置、透传数据发送功能
  *          依赖串口DMA FIFO接收模块进行指令应答解析
  */
#include "lora_driver.h"
#include "main.h"
#include "uart_dma_fifo.h"
#include <string.h>

// 引用HAL库串口句柄，LoRa模块挂载在USART2
extern UART_HandleTypeDef huart2;

/**
 * @brief  向LoRa模块发送配置命令，并等待匹配应答
 * @param  cmd        待发送的配置命令数组
 * @param  cmd_len    发送命令字节长度
 * @param  resp       预期接收的应答数据缓冲区
 * @param  resp_len   需要匹配的应答字节长度
 * @param  timeout_ms 超时等待时间，单位ms
 * @retval true  收到匹配应答，命令执行成功
 * @retval false 超时未收到正确应答，执行失败
 * @note   执行前先清空串口FIFO残留数据，避免旧数据干扰应答判断
 */
static bool lora_send_cmd(uint8_t *cmd, uint8_t cmd_len, uint8_t *resp, uint8_t resp_len, uint32_t timeout_ms)
{
	// 清空串口FIFO中残留数据，防止历史数据干扰本次指令应答
	while (uart_dma_fifo_available()) {
		uint8_t d;
		uart_dma_fifo_read_byte(&d);
	}

	// 通过串口发送配置指令给LoRa模块
	HAL_UART_Transmit(&huart2, cmd, cmd_len, timeout_ms);
	// 记录起始时间，做超时控制
	uint32_t start = HAL_GetTick();

	// 循环等待应答，超时则退出
	while ((HAL_GetTick() - start) < timeout_ms) {
		// 判断FIFO中是否积累够预期应答字节数
		if (uart_dma_fifo_available() >= resp_len) {
			uint8_t buf[16];

			// 从FIFO读取指定长度应答数据
			for (uint8_t i = 0; i < resp_len; i++) uart_dma_fifo_read_byte(&buf[i]);

			// 比对应答数据，一致则返回成功
			if (memcmp(buf, resp, resp_len) == 0) return true;
		}

		// 延时轮询，降低CPU占用
		HAL_Delay(1);
	}

	// 超时未匹配到正确应答
	return false;
}

/**
 * @brief  初始化LoRa模块所用GPIO引脚，配置模式与速率
 * @note   MDO、MD1为模式控制输出脚；AUX为模块状态输入检测脚
 *         初始化后默认切换到正常工作模式，等待模块就绪
 */
void lora_init(void)
{
	// 定义GPIO初始化结构体
	GPIO_InitTypeDef gpio = {0};
	// 推挽输出模式
	gpio.Mode = GPIO_MODE_OUTPUT_PP;
	// 低速GPIO速率
	gpio.Speed = GPIO_SPEED_FREQ_LOW;

	// 配置LORA_MDO引脚为输出
	gpio.Pin = LORA_MDO_PIN;
	HAL_GPIO_Init(LORA_MDO_PORT, &gpio);

	// 配置LORA_MD1引脚为输出
	gpio.Pin = LORA_MD1_PIN;
	HAL_GPIO_Init(LORA_MD1_PORT, &gpio);

	// 切换为输入模式，配置AUX状态检测引脚
	gpio.Mode = GPIO_MODE_INPUT;
	gpio.Pin = LORA_AUX_PIN;
	HAL_GPIO_Init(LORA_AUX_PORT, &gpio);

	// 初始化完成，设置为正常透传模式
	lora_set_mode(LORA_MODE_NORMAL);

	// 循环等待LoRa模块AUX就绪
	while (!lora_is_ready()) HAL_Delay(10);
}

/**
 * @brief  切换LoRa模块工作模式
 * @param  mode 可选：配置模式/正常透传模式/休眠模式
 * @note   切换模式前必须等待模块AUX就绪，配置电平后适当延时稳定
 */
void lora_set_mode(LoraMode_t mode)
{
	// 等待模块空闲就绪，再切换模式
	while (!lora_is_ready()) HAL_Delay(1);

	// 根据模式设置MDO、MD1引脚电平
	switch (mode) {
	// 配置模式：MDO=低，MD1=低
	case LORA_MODE_CONFIG:
		HAL_GPIO_WritePin(LORA_MDO_PORT, LORA_MDO_PIN, GPIO_PIN_RESET);
		HAL_GPIO_WritePin(LORA_MD1_PORT, LORA_MD1_PIN, GPIO_PIN_RESET);
		HAL_Delay(50);
		break;

	// 正常透传模式：MDO=高，MD1=低
	case LORA_MODE_NORMAL:
		HAL_GPIO_WritePin(LORA_MDO_PORT, LORA_MDO_PIN, GPIO_PIN_SET);
		HAL_GPIO_WritePin(LORA_MD1_PORT, LORA_MD1_PIN, GPIO_PIN_RESET);
		HAL_Delay(20);
		break;

	// 休眠模式：MDO=高，MD1=高
	case LORA_MODE_SLEEP:
		HAL_GPIO_WritePin(LORA_MDO_PORT, LORA_MDO_PIN, GPIO_PIN_SET);
		HAL_GPIO_WritePin(LORA_MD1_PORT, LORA_MD1_PIN, GPIO_PIN_SET);
		HAL_Delay(10);
		break;
	}
}

/**
 * @brief  检测LoRa模块是否就绪空闲
 * @retval true  AUX引脚为高电平，模块空闲就绪
 * @retval false AUX引脚为低电平，模块忙碌收发数据
 */
bool lora_is_ready(void)
{
	return HAL_GPIO_ReadPin(LORA_AUX_PORT, LORA_AUX_PIN) == GPIO_PIN_SET;
}

/**
  * @brief 配置 LoRa 模块为透明传输模式
  * @retval true 配置成功
  * @note   内部配置代码已注释屏蔽，直接切回正常工作模式
  */
bool lora_config(void)
{
	/* Module parameters must be configured separately; report AUX readiness only. */
//    lora_set_mode(LORA_MODE_CONFIG);
//    HAL_Delay(10);
//
//    /* 设置为透明传输模式（寄存器 0x07 = 0x0001）*/
//    uint8_t cmd_mode[] = {0x80, 0x07, 0x02, 0x01, 0x00};
//    ok = lora_send_cmd(cmd_mode, sizeof(cmd_mode), cmd_mode, 3, 200);
//    if (!ok) goto exit;
//
//    /* 设置信道、功率、空速（寄存器 0x06）*/
//    uint16_t ch_pow_spd = (LORA_DEFAULT_CHANNEL << 5) | (LORA_DEFAULT_POWER << 3) | LORA_DEFAULT_SPEED;
//    uint8_t cmd_ch[] = {0x80, 0x06, 0x02, (uint8_t)(ch_pow_spd & 0xFF), (uint8_t)(ch_pow_spd >> 8)};
//    ok = lora_send_cmd(cmd_ch, sizeof(cmd_ch), cmd_ch, 3, 200);
//
//exit:
	// 无论配置是否执行，最终切回正常透传模式
	lora_set_mode(LORA_MODE_NORMAL);
	return lora_is_ready();
}

/**
  * @brief 透传发送数据（直接通过串口发给 LoRa 模块）
  * @param data 用户数据（已包含完整协议帧）
  * @param len  数据长度
  * @retval true 发送成功并等待模块空闲
  * @retval false 模块未就绪 / 超出单包最大长度 / 发送超时
  * @note   LoRa模块限制单包最大230字节，超出直接拒绝发送
  */
bool lora_send_transparent(uint8_t *data, uint16_t len)
{
	// 模块忙碌，直接返回发送失败
	if (!lora_is_ready()) return false;

	// 限制单包最大长度，超出模块承载范围
	if (len > 230) return false;   /* 模块单包最大 230 字节 */

	// 串口发送透传数据到LoRa模块
	HAL_UART_Transmit(&huart2, data, len, 100);
	/* 等待发送完成（AUX 拉高）*/
	uint32_t start = HAL_GetTick();

	// 循环等待模块发送完成就绪，加入超时保护
	while (!lora_is_ready()) {
		if ((HAL_GetTick() - start) > 500) return false;
	}

	return true;
}
