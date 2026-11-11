// aht30.c
#include "aht30.h"

static I2C_HandleTypeDef *aht30_hi2c; // 存储 I2C 句柄
static uint8_t AHT30_Cal_Flag = 0;    // 初始化状态标志 (0: 未校准, 1: 已校准)

// 发送命令到 AHT30 的辅助函数
static HAL_StatusTypeDef AHT30_SendCmd(uint8_t cmd[3])
{
	return HAL_I2C_Master_Transmit(aht30_hi2c, (0x70 << 1), cmd, 3, 0xFFFF);
}

// 从 AHT30 读取原始数据的辅助函数
static HAL_StatusTypeDef AHT30_ReadData(uint8_t *buffer)
{
	return HAL_I2C_Master_Receive(aht30_hi2c, (0x70 << 1), buffer, 7, 0xFFFF);
}

// 初始化 AHT30 传感器
HAL_StatusTypeDef AHT30_Init(I2C_HandleTypeDef *hi2c)
{
	aht30_hi2c = hi2c;
	HAL_StatusTypeDef ret = HAL_OK;
	uint8_t read_buffer[7] = {0};
	uint8_t init_cmd[3] = {0xBE, 0x08, 0x00}; // 初始化命令

	ret = AHT30_SendCmd(init_cmd);

	if (ret != HAL_OK) return ret;

	HAL_Delay(10);

	ret = AHT30_ReadData(read_buffer);

	if (ret != HAL_OK) return ret;

	// 检查校准使能位 (bit[3])
	AHT30_Cal_Flag = (read_buffer[0] & 0x08) ? 1 : 0;
	return HAL_OK;
}

// 读取温湿度数据
HAL_StatusTypeDef AHT30_Read(I2C_HandleTypeDef *hi2c, uint16_t *temp, uint16_t *humi)
{
	aht30_hi2c = hi2c;
	uint8_t read_buffer[7] = {0};
	uint8_t measure_cmd[3] = {0xAC, 0x33, 0x00}; // 触发测量命令 (普通模式)

	// 1. 发送测量命令
	if (AHT30_SendCmd(measure_cmd) != HAL_OK) return HAL_ERROR;

	HAL_Delay(80); // 等待测量完成[reference:1]

	// 2. 读取 7 字节原始数据
	if (AHT30_ReadData(read_buffer) != HAL_OK) return HAL_ERROR;

	// 3. 检查状态字节 (read_buffer[0]): bit[7] 忙标志不能为1, bit[3] 校准标志需为1
	if ((read_buffer[0] & 0x80) || ((read_buffer[0] & 0x08) == 0)) {
		return HAL_ERROR;
	}

	// --- 数据转换 ---
	uint32_t raw_t = 0, raw_h = 0;
	raw_h = (read_buffer[1] << 12) | (read_buffer[2] << 4) | ((read_buffer[3] & 0xF0) >> 4);
	raw_t = ((read_buffer[3] & 0x0F) << 16) | (read_buffer[4] << 8) | read_buffer[5];

	// 根据手册公式计算
	// 温度 (℃) = raw_t * 200 / 2^20 - 50
	float temp_f = (float)raw_t * 200.0f / 1048576.0f - 50.0f;
	// 湿度 (%RH) = raw_h * 100 / 2^20
	float humi_f = (float)raw_h * 100.0f / 1048576.0f;

	// 将浮点数转换为协议要求的整数 (0.1: 25.3℃ -> 253)
	if (temp) *temp = (uint16_t)(temp_f * 10);

	if (humi) *humi = (uint16_t)(humi_f * 10);

	return HAL_OK;
}
