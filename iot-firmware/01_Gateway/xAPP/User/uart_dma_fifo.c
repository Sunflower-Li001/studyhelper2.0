/**
  * @file    uart_dma_fifo.c
  * @brief   使用通用环形缓冲区实现两个串口的 DMA+空闲中断 FIFO 接收
  * @detail  USART2 适配 LoRa 模块、USART3 适配 ESP8266 模块
  *          基于 HAL_UARTEx_ReceiveToIdle_DMA 空闲中断，自动分包存入环形缓冲区
  *          上层业务直接从FIFO读取字节，无需关心底层DMA与中断细节
  */
#include "uart_dma_fifo.h"
#include "ring_buffer.h"
#include "main.h"
#include <stdbool.h>

/* 引入外部串口与DMA硬件句柄 */
extern UART_HandleTypeDef huart2;
extern DMA_HandleTypeDef hdma_usart2_rx;
extern UART_HandleTypeDef huart3;
extern DMA_HandleTypeDef hdma_usart3_rx;

/* ==================== USART2 配置（对接 LoRa 模块） ==================== */
// USART2 环形FIFO缓冲区总大小
#define UART2_RX_FIFO_SIZE   256
// USART2 DMA单次接收缓存大小
#define UART2_DMA_BUF_SIZE   64

// USART2 环形缓冲区底层存储数组
static uint8_t uart2_fifo_buf[UART2_RX_FIFO_SIZE];
// USART2 DMA 临时接收缓存
static uint8_t uart2_dma_buf[UART2_DMA_BUF_SIZE];
// USART2 环形缓冲区管理结构体
static ring_buffer_t uart2_rb;

/* ==================== USART3 配置（对接 ESP8266 模块） ==================== */
// ESP8266 报文响应较长，配置更大FIFO缓存
#define UART3_RX_FIFO_SIZE   512
// USART3 DMA单次接收缓存大小
#define UART3_DMA_BUF_SIZE   128

// USART3 环形缓冲区底层存储数组
uint8_t uart3_fifo_buf[UART3_RX_FIFO_SIZE];
// USART3 DMA 临时接收缓存
uint8_t uart3_dma_buf[UART3_DMA_BUF_SIZE];
// USART3 环形缓冲区管理结构体
ring_buffer_t uart3_rb;

/* -------------------- 串口空闲中断接收回调函数（由HAL库自动调用） -------------------- */
/**
 * @brief  UART 空闲中断 + DMA 接收事件回调
 * @param  huart: 串口句柄指针
 * @param  Size: 本次DMA接收到的有效字节数
 * @note   串口空闲触发中断后，将DMA缓存数据逐字节写入环形缓冲区
 *         重新开启下一次DMA空闲接收，并关闭DMA半传输中断，避免重复触发
 */
void HAL_UARTEx_RxEventCallback(UART_HandleTypeDef *huart, uint16_t Size)
{
	// 处理 USART2 LoRa 串口
	if (huart->Instance == USART2) {
		// 将DMA缓存收到的数据逐个写入环形FIFO
		for (uint16_t i = 0; i < Size; i++) {
			ring_buffer_write(&uart2_rb, uart2_dma_buf[i]);
		}

		// 重新开启DMA空闲中断接收，等待下一包数据
		HAL_UARTEx_ReceiveToIdle_DMA(&huart2, uart2_dma_buf, UART2_DMA_BUF_SIZE);
		// 关闭DMA半传输中断，只使用空闲中断分包
		__HAL_DMA_DISABLE_IT(&hdma_usart2_rx, DMA_IT_HT);
	}
	// 处理 USART3 ESP8266 串口
	else if (huart->Instance == USART3) {
		// 将DMA缓存收到的数据逐个写入环形FIFO
		for (uint16_t i = 0; i < Size; i++) {
			ring_buffer_write(&uart3_rb, uart3_dma_buf[i]);
		}

		// 重新开启DMA空闲中断接收
		HAL_UARTEx_ReceiveToIdle_DMA(&huart3, uart3_dma_buf, UART3_DMA_BUF_SIZE);
		// 关闭DMA半传输中断，防止多余中断干扰
		__HAL_DMA_DISABLE_IT(&hdma_usart3_rx, DMA_IT_HT);
	}
}

/* -------------------- USART2 对外业务接口 -------------------- */
/**
 * @brief  USART2 DMA FIFO 接收初始化
 * @param  无
 * @retval 无
 * @note   初始化环形缓冲区、启动DMA空闲中断接收、屏蔽半传输中断
 */
void uart2_dma_fifo_init(void)
{
	// 初始化USART2对应的环形缓冲区
	ring_buffer_init(&uart2_rb, uart2_fifo_buf, UART2_RX_FIFO_SIZE);
	// 启动DMA空闲模式接收
	HAL_UARTEx_ReceiveToIdle_DMA(&huart2, uart2_dma_buf, UART2_DMA_BUF_SIZE);
	// 关闭DMA半传输中断
	__HAL_DMA_DISABLE_IT(&hdma_usart2_rx, DMA_IT_HT);
}

/**
 * @brief  从USART2 FIFO读取单个字节
 * @param  byte: 读取数据存放指针
 * @retval true:读取成功  false:FIFO为空无数据
 */
bool uart2_fifo_read_byte(uint8_t *byte)
{
	return ring_buffer_read(&uart2_rb, byte);
}

/**
 * @brief  获取USART2 FIFO当前有效数据个数
 * @retval 可读取的字节数量
 */
uint32_t uart2_fifo_available(void)
{
	return ring_buffer_available(&uart2_rb);
}

/* -------------------- USART3 对外业务接口 -------------------- */
/**
 * @brief  USART3 DMA FIFO 接收初始化
 * @param  无
 * @retval 无
 * @note   初始化环形缓冲区、启动DMA空闲中断接收、屏蔽半传输中断
 */
void uart3_dma_fifo_init(void)
{
	// 初始化USART3对应的环形缓冲区
	ring_buffer_init(&uart3_rb, uart3_fifo_buf, UART3_RX_FIFO_SIZE);
	// 启动DMA空闲模式接收
	HAL_UARTEx_ReceiveToIdle_DMA(&huart3, uart3_dma_buf, UART3_DMA_BUF_SIZE);
	// 关闭DMA半传输中断
	__HAL_DMA_DISABLE_IT(&hdma_usart3_rx, DMA_IT_HT);
}

/**
 * @brief  从USART3 FIFO读取单个字节
 * @param  byte: 读取数据存放指针
 * @retval true:读取成功  false:FIFO为空无数据
 */
bool uart3_fifo_read_byte(uint8_t *byte)
{
	return ring_buffer_read(&uart3_rb, byte);
}

/**
 * @brief  获取USART3 FIFO当前有效数据个数
 * @retval 可读取的字节数量
 */
uint32_t uart3_fifo_available(void)
{
	return ring_buffer_available(&uart3_rb);
}
