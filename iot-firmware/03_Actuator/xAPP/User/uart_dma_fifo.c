/**
  * @file    uart_dma_fifo.c
  * @brief   基于环形FIFO + DMA + 串口空闲中断的UART接收实现
  * @details 核心设计思路：
  *          1. 利用DMA自动接收串口数据到硬件缓冲区，减少CPU中断频率
  *          2. 串口空闲中断触发时，将DMA缓冲区数据批量写入环形FIFO
  *          3. 主循环从环形FIFO中读取数据，实现中断/主循环解耦
  *          4. 环形FIFO采用2的幂次方大小，通过位运算实现高效取模
  * @note    仅适配USART2，如需扩展其他串口需修改相关句柄和宏定义
  */
#include "uart_dma_fifo.h"
#include "main.h"
#include <stdbool.h>

/* 外部声明：由HAL库自动生成的串口/DMA句柄（在main.c或stm32xxxx_hal_msp.c中定义） */
extern UART_HandleTypeDef huart2;    // USART2句柄
extern DMA_HandleTypeDef hdma_usart2_rx;  // USART2接收DMA句柄

/* -------------------------- 宏定义配置区 -------------------------- */
/* 环形FIFO总大小：必须是2的幂次方（如128/256/512），便于位运算替代取模 */
#define RX_FIFO_SIZE   256
/* DMA硬件缓冲区大小：建议小于等于FIFO大小，单次空闲中断最大接收字节数 */
#define DMA_BUF_SIZE   64
/* ------------------------------------------------------------------ */

/**
 * @brief  环形FIFO结构体定义（静态全局，仅本文件可见）
 * @note   采用volatile修饰读写指针，防止编译器优化导致中断/主循环访问异常
 *         in: 写指针，指向下一个待写入的位置（中断中修改）
 *         out: 读指针，指向当前待读取的位置（主循环中修改）
 *         buffer: FIFO数据存储数组
 */
static struct {
	volatile uint32_t in;      /* FIFO写指针（中断上下文修改，需volatile） */
	volatile uint32_t out;     /* FIFO读指针（主循环上下文修改，需volatile） */
	uint8_t buffer[RX_FIFO_SIZE]; /* FIFO数据缓冲区 */
} fifo = { .in = 0, .out = 0 };  /* 初始化为空FIFO */

/* DMA接收硬件缓冲区：DMA直接从串口数据寄存器读取数据到该数组 */
uint8_t dma_rx_buf[DMA_BUF_SIZE];

/**
 * @brief   向环形FIFO写入单个字节（内部接口，仅本文件调用）
 * @param   data 要写入的字节数据
 * @retval  true: 写入成功; false: FIFO已满，写入失败（数据丢弃）
 * @note    1. 采用"先判断后写入"逻辑，避免覆盖未读取的数据
 *          2. 利用位运算 (size-1) 替代取模运算，提升效率（仅size为2的幂次方有效）
 *          3. 中断上下文调用，需保证操作原子性（本函数无耗时操作，无需关中断）
 */
static bool fifo_write(uint8_t data)
{
	/* 计算下一个写指针位置：(in + 1) % RX_FIFO_SIZE，位运算优化 */
	uint32_t next_in = (fifo.in + 1) & (RX_FIFO_SIZE - 1);

	/* 写指针追上读指针，说明FIFO已满 */
	if (next_in == fifo.out) {
		return false;   /* FIFO满，丢弃当前字节 */
	}

	/* 写入数据到当前写指针位置 */
	fifo.buffer[fifo.in] = data;
	/* 更新写指针到下一个位置 */
	fifo.in = next_in;

	return true;
}

/**
 * @brief   从环形FIFO读取单个字节（内部接口，仅本文件调用）
 * @param   data 存储读取字节的指针（输出参数）
 * @retval  true: 读取成功; false: FIFO为空，读取失败
 * @note    1. 主循环上下文调用，无需考虑中断原子性（仅读指针被主循环修改）
 *          2. 输出参数需保证非NULL（外部调用需校验）
 */
static bool fifo_read(uint8_t *data)
{
	/* 写指针等于读指针，说明FIFO为空 */
	if (fifo.in == fifo.out) {
		return false;
	}

	/* 从当前读指针位置读取数据 */
	*data = fifo.buffer[fifo.out];
	/* 更新读指针到下一个位置（位运算优化取模） */
	fifo.out = (fifo.out + 1) & (RX_FIFO_SIZE - 1);

	return true;
}

/**
 * @brief   获取环形FIFO中有效数据字节数
 * @retval  FIFO中未读取的字节数
 * @note    1. 公式：(in - out) & (size - 1) 兼容写指针溢出（超过size）的情况
 *          2. 支持并发访问（in/out分别由中断/主循环修改，结果可能存在瞬时误差，但不影响安全性）
 */
static uint32_t fifo_available(void)
{
	return (fifo.in - fifo.out) & (RX_FIFO_SIZE - 1);
}

/**
 * @brief   清空环形FIFO（重置读写指针）
 * @note    中断上下文和主循环上下文均可调用，无数据竞争风险
 */
static void fifo_reset(void)
{
	/* 原子操作重置指针，避免部分修改导致的FIFO状态异常 */
	fifo.in = 0;
	fifo.out = 0;
}

/**
  * @brief  串口空闲中断回调函数（HAL库回调）
  * @param  huart 串口句柄指针（区分不同串口）
  * @param  Size  DMA接收到的有效数据字节数
  * @details 核心流程：
  *          1. 校验串口实例，确保是目标串口（USART2）
  *          2. 将DMA缓冲区中的数据批量写入环形FIFO
  *          3. 重新启动DMA接收，等待下一次空闲中断
  *          4. 禁用DMA半传输中断（仅使用空闲中断，减少中断次数）
  * @note   1. 该函数在中断上下文执行，需尽量缩短执行时间
  *          2. 批量写入FIFO比单字节中断更高效，减少CPU负载
  *          3. 必须重新启动DMA，否则后续数据无法接收
  */
void HAL_UARTEx_RxEventCallback(UART_HandleTypeDef *huart, uint16_t Size)
{
	/* 仅处理USART2的空闲中断 */
	if (huart->Instance == USART2) {
		/* 遍历DMA缓冲区，将数据逐字节写入环形FIFO */
		for (uint16_t i = 0; i < Size; i++) {
			(void)fifo_write(dma_rx_buf[i]);  // 忽略写入失败（FIFO满时丢弃）
		}

		/* 重新启动DMA+空闲中断接收：核心操作，保证串口持续接收 */
		HAL_UARTEx_ReceiveToIdle_DMA(&huart2, dma_rx_buf, DMA_BUF_SIZE);
		/* 禁用DMA半传输中断（仅保留空闲中断），避免不必要的中断触发 */
		__HAL_DMA_DISABLE_IT(&hdma_usart2_rx, DMA_IT_HT);
	}
}

/**
  * @brief  初始化UART DMA FIFO接收模块
  * @details 初始化流程：
  *          1. 重置环形FIFO，清空历史数据
  *          2. 启动DMA+空闲中断接收模式
  *          3. 禁用DMA半传输中断，仅使用空闲中断
  * @note   需在系统初始化后调用（如main函数中，HAL初始化完成后）
  */
void uart_dma_fifo_init(void)
{
	/* 初始化FIFO为清空状态 */
	fifo_reset();

	/* 启动DMA接收：
	   HAL_UARTEx_ReceiveToIdle_DMA 是HAL库扩展函数，支持空闲中断+DMA接收
	   参数说明：
	   &huart2: 目标串口句柄
	   dma_rx_buf: DMA接收缓冲区
	   DMA_BUF_SIZE: DMA接收缓冲区大小
	*/
	HAL_UARTEx_ReceiveToIdle_DMA(&huart2, dma_rx_buf, DMA_BUF_SIZE);

	/* 禁用DMA半传输中断（DMA_IT_HT）：
	   若不禁用，当DMA接收一半数据时会触发中断，增加不必要的中断处理
	   仅保留空闲中断（IDLE）和传输完成中断（TC）
	*/
	__HAL_DMA_DISABLE_IT(&hdma_usart2_rx, DMA_IT_HT);
}

/**
 * @brief   从UART FIFO中读取单个字节（对外接口）
 * @param   byte 存储读取字节的指针（输出参数）
 * @retval  true: 读取成功; false: FIFO为空，无数据可读
 * @note    1. 外部调用时需校验byte指针非NULL，避免空指针访问
 *          2. 非阻塞接口，主循环可轮询该函数读取数据
 */
bool uart_dma_fifo_read_byte(uint8_t *byte)
{
	return fifo_read(byte);
}

/**
 * @brief   获取UART FIFO中可读取的字节数（对外接口）
 * @retval  FIFO中未读取的有效字节数
 * @note    外部可通过该函数判断是否有足够数据，避免频繁调用read_byte失败
 */
uint32_t uart_dma_fifo_available(void)
{
	return fifo_available();
}
