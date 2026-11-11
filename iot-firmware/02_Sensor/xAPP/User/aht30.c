#include "aht30.h"

static I2C_HandleTypeDef *aht30_hi2c = NULL;

// 发送3字节命令（内部自动组合7位地址并左移）
static HAL_StatusTypeDef AHT30_SendCmd(uint8_t cmd0, uint8_t cmd1, uint8_t cmd2)
{
	uint8_t cmd[3] = {cmd0, cmd1, cmd2};
	return HAL_I2C_Master_Transmit(aht30_hi2c, (AHT30_ADDR << 1), cmd, 3, 100);
}

// 读取6字节数据
static HAL_StatusTypeDef AHT30_ReadData(uint8_t *buffer)
{
	return HAL_I2C_Master_Receive(aht30_hi2c, (AHT30_ADDR << 1), buffer, 6, 100);
}

// 初始化 + 连接检测（检查校准标志位）
HAL_StatusTypeDef AHT30_Init(I2C_HandleTypeDef *hi2c)
{
	aht30_hi2c = hi2c;
	uint8_t buffer[6] = {0};

	// 1. 软复位
	AHT30_SendCmd(AHT30_CMD_RESET, 0x00, 0x00);
	HAL_Delay(20);

	// 2. 发送初始化命令
	if (AHT30_SendCmd(AHT30_CMD_INIT, 0x08, 0x00) != HAL_OK) {
		return HAL_ERROR;
	}

	HAL_Delay(20);

	// 3. 触发一次测量，读取状态
	AHT30_SendCmd(AHT30_CMD_MEASURE, 0x33, 0x00);
	HAL_Delay(100);

	if (AHT30_ReadData(buffer) != HAL_OK) {
		return HAL_ERROR;
	}

	// 检查校准标志位 (bit3) 且忙标志(bit7)为0
	if ((buffer[0] & 0x80) || ((buffer[0] & 0x08) == 0)) {
		return HAL_ERROR;
	}

	return HAL_OK;
}

// 读取温湿度
HAL_StatusTypeDef AHT30_Read(I2C_HandleTypeDef *hi2c, uint16_t *temp, uint16_t *humi)
{
	aht30_hi2c = hi2c;
	uint8_t buffer[6] = {0};

	// 1. 发送测量命令
	if (AHT30_SendCmd(AHT30_CMD_MEASURE, 0x33, 0x00) != HAL_OK) {
		return HAL_ERROR;
	}

	HAL_Delay(100);   // 等待测量完成

	// 2. 读取6字节数据
	if (AHT30_ReadData(buffer) != HAL_OK) {
		return HAL_ERROR;
	}

	// 3. 检查状态
	if ((buffer[0] & 0x80) || ((buffer[0] & 0x08) == 0)) {
		return HAL_ERROR;
	}

	// 4. 提取湿度 (20bit) 和温度 (20bit)
	uint32_t raw_h = ((uint32_t)buffer[1] << 12) |
					 ((uint32_t)buffer[2] << 4)  |
					 ((buffer[3] & 0xF0) >> 4);

	uint32_t raw_t = ((uint32_t)(buffer[3] & 0x0F) << 16) |
					 ((uint32_t)buffer[4] << 8) |
					 (uint32_t)buffer[5];

	// 5. 转换公式 (2^20 = 1048576)
	float humi_f = (float)raw_h * 100.0f / 1048576.0f;
	float temp_f = (float)raw_t * 200.0f / 1048576.0f - 50.0f;

	// 6. 转为放大10倍的整数
	if (temp) *temp = (uint16_t)(int16_t)(temp_f * 10);

	if (humi) *humi = (uint16_t)(humi_f * 10);

	return HAL_OK;
}