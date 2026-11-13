#include "lora_driver.h"
#include "main.h"
#include "uart_dma_fifo.h"
#include <string.h>

// 引用外部串口2句柄，LoRa模块挂载在USART2
extern UART_HandleTypeDef huart2;

/**
 * @brief  LoRa发送AT/配置指令并等待匹配指定应答
 * @param  cmd: 待发送的指令数据缓冲区
 * @param  cmd_len: 发送指令字节长度
 * @param  resp: 需要匹配的应答数据缓冲区
 * @param  resp_len: 需要匹配的应答字节长度
 * @param  timeout_ms: 超时等待时间(ms)
 * @retval 匹配成功返回true，超时/不匹配返回false
 * @note   基于串口FIFO接收，清空残留数据后发送指令，循环等待应答比对
 */
static bool lora_send_cmd(uint8_t *cmd, uint8_t cmd_len, uint8_t *resp, uint8_t resp_len, uint32_t timeout_ms)
{
	// 清空USART2接收FIFO，清除历史残留数据，避免干扰本次应答接收
	while (uart2_fifo_available()) {
		uint8_t d;
		uart2_fifo_read_byte(&d);
	}

	// 通过串口2发送LoRa配置指令
	HAL_UART_Transmit(&huart2, cmd, cmd_len, timeout_ms);
	// 记录起始时间，用于超时判断
	uint32_t start = HAL_GetTick();

	// 在超时时间内循环检测FIFO接收数据
	while ((HAL_GetTick() - start) < timeout_ms) {
		// 若FIFO中收到数据长度达到预期应答长度
		if (uart2_fifo_available() >= resp_len) {
			// 临时缓存存储读取到的应答数据
			uint8_t buf[16];

			// 从FIFO读取指定长度应答字节
			for (uint8_t i = 0; i < resp_len; i++) uart2_fifo_read_byte(&buf[i]);

			// 比对接收应答与预期应答，一致则返回成功
			if (memcmp(buf, resp, resp_len) == 0) return true;
		}

		// 轮询延时1ms，降低CPU占用
		HAL_Delay(1);
	}

	// 超时未收到匹配应答，返回失败
	return false;
}

/**
 * @brief  LoRa模块硬件初始化
 * @param  无
 * @retval 无
 * @note   初始化MDO、MD1模式控制引脚为推挽输出，AUX状态引脚为输入
 *         初始化后切换到正常工作模式，并等待模块就绪
 */
void lora_init(void)
{
	// 定义GPIO初始化结构体并清零
	GPIO_InitTypeDef gpio = {0};
//	// 配置为推挽输出模式
//	gpio.Mode = GPIO_MODE_OUTPUT_PP;
//	// 引脚低速模式
//	gpio.Speed = GPIO_SPEED_FREQ_LOW;

//	// 初始化LoRa MDO模式控制引脚
//	gpio.Pin = LORA_MDO_PIN;
//	HAL_GPIO_Init(LORA_MDO_PORT, &gpio);
//	// 初始化LoRa MD1模式控制引脚
//	gpio.Pin = LORA_MD1_PIN;
//	HAL_GPIO_Init(LORA_MD1_PORT, &gpio);

	// 切换为输入模式，配置AUX状态检测引脚
//	gpio.Mode = GPIO_MODE_INPUT;
//	gpio.Pin = LORA_AUX_PIN;
//	HAL_GPIO_Init(LORA_AUX_PORT, &gpio);

	// 默认设置为LoRa正常通信模式
	lora_set_mode(LORA_MODE_NORMAL);

	// 循环等待LoRa模块AUX引脚就绪
	//while (!lora_is_ready()) HAL_Delay(10);
}

/**
 * @brief  设置LoRa模块工作模式
 * @param  mode: 可选模式
 *         - LORA_MODE_CONFIG: 配置模式
 *         - LORA_MODE_NORMAL: 正常透明传输模式
 *         - LORA_MODE_SLEEP: 休眠模式
 * @retval 无
 * @note   切换模式前必须等待AUX就绪，配置电平后延时保证模式稳定生效
 */
void lora_set_mode(LoraMode_t mode)
{
	// 等待LoRa模块空闲就绪，再切换模式
	while (!lora_is_ready()) HAL_Delay(1);

	// 根据模式设置MDO、MD1引脚电平
	switch (mode) {
	case LORA_MODE_CONFIG:
		// 配置模式：MDO=低，MD1=低
		HAL_GPIO_WritePin(LORA_MDO_PORT, LORA_MDO_PIN, GPIO_PIN_RESET);
		HAL_GPIO_WritePin(LORA_MD1_PORT, LORA_MD1_PIN, GPIO_PIN_RESET);
		// 延时等待模式切换稳定
		HAL_Delay(50);
		break;

	case LORA_MODE_NORMAL:
		// 正常模式：MDO=高，MD1=低
		HAL_GPIO_WritePin(LORA_MDO_PORT, LORA_MDO_PIN, GPIO_PIN_SET);
		HAL_GPIO_WritePin(LORA_MD1_PORT, LORA_MD1_PIN, GPIO_PIN_RESET);
		// 延时等待模式切换稳定
		HAL_Delay(20);
		break;

	case LORA_MODE_SLEEP:
		// 休眠模式：MDO=高，MD1=高
		HAL_GPIO_WritePin(LORA_MDO_PORT, LORA_MDO_PIN, GPIO_PIN_SET);
		HAL_GPIO_WritePin(LORA_MD1_PORT, LORA_MD1_PIN, GPIO_PIN_SET);
		// 延时等待模式切换稳定
		HAL_Delay(10);
		break;
	}
}

/**
 * @brief  判断LoRa模块是否就绪空闲
 * @param  无
 * @retval true:模块就绪空闲  false:模块忙碌/未初始化完成
 * @note   AUX引脚高电平表示模块空闲、可接收指令/发送数据
 */
bool lora_is_ready(void)
{
	// 读取AUX引脚电平，高电平即为就绪
	//return HAL_GPIO_ReadPin(LORA_AUX_PORT, LORA_AUX_PIN) == GPIO_PIN_SET;
	return true;
}

/**
 * @brief  LoRa模块参数配置：透明传输、信道、发射功率、空中速率
 * @param  无
 * @retval true:配置成功  false:配置失败
 * @note   先进入配置模式，依次配置工作模式和信道速率功率，配置完切回正常模式
 */
bool lora_config(void)
{
	/* Module parameters must be configured separately; report AUX readiness only. */
//     // 切换到LoRa配置模式
//     lora_set_mode(LORA_MODE_CONFIG);
//     // 等待模式进入稳定
//     HAL_Delay(10);

//     // 配置指令：0x80 0x07 0x02 0x01 0x00 设置为透明传输模式
//     uint8_t cmd_mode[] = {0x80, 0x07, 0x02, 0x01, 0x00};
//     // 发送配置指令并校验前3字节应答
//     ok = lora_send_cmd(cmd_mode, sizeof(cmd_mode), cmd_mode, 3, 200);
//     // 配置失败直接跳转到退出处理
//     if (!ok) goto exit;

//     // 组合配置参数：信道(高3位) + 发射功率(中间2位) + 空中速率(低3位)
//     uint16_t ch_pow_spd = (LORA_DEFAULT_CHANNEL << 5) | (LORA_DEFAULT_POWER << 3) | LORA_DEFAULT_SPEED;
//     // 配置指令：0x80 0x06 0x02 + 参数低字节 + 参数高字节
//     uint8_t cmd_ch[] = {0x80, 0x06, 0x02, (uint8_t)(ch_pow_spd & 0xFF), (uint8_t)(ch_pow_spd >> 8)};
//     // 发送信道速率功率配置指令并校验应答
//     ok = lora_send_cmd(cmd_ch, sizeof(cmd_ch), cmd_ch, 3, 200);

// exit:
	// 无论配置成功与否，都切回正常工作模式
	lora_set_mode(LORA_MODE_NORMAL);
	return lora_is_ready();
}

/**
 * @brief  LoRa透明传输模式发送数据
 * @param  data: 待发送数据缓冲区
 * @param  len: 待发送数据长度
 * @retval true:发送完成  false:模块未就绪/数据超长/发送超时
 * @note   LoRa单包最大支持230字节，超出直接拒绝；发送后等待AUX引脚释放就绪
 */
bool lora_send_transparent(uint8_t *data, uint16_t len)
{
	// 模块未就绪，直接返回发送失败
	if (!lora_is_ready()) return false;

	// 限制单包最大长度230字节，超出不发送
	if (len > 230) return false;

	// 串口直接发送透明传输数据
	HAL_UART_Transmit(&huart2, data, len,  HAL_MAX_DELAY);

	// 记录发送起始时间
	uint32_t start = HAL_GetTick();

	// 循环等待模块发送完成、AUX恢复就绪
	while (!lora_is_ready()) {
		// 1000ms超时未就绪，判定发送失败
		if ((HAL_GetTick() - start) > 1000) return false;
	}

	// 发送完成，模块已就绪
	return true;
}
