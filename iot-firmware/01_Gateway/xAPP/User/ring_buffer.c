#include "ring_buffer.h"

/**
 * @brief  环形缓冲区初始化
 * @param  rb    : 环形缓冲区结构体指针
 * @param  buf   : 外部提供的数据存储数组地址
 * @param  size  : 缓冲区大小（必须为2的整数次幂）
 * @retval 无
 * @note   初始化读写指针、绑定缓存数组与缓存容量
 */
void ring_buffer_init(ring_buffer_t *rb, uint8_t *buf, uint32_t size)
{
	// 写指针初始位置置0
	rb->in = 0;
	// 读指针初始位置置0
	rb->out = 0;
	// 绑定外部数据缓存数组
	rb->buffer = buf;
	// 设置缓冲区最大容量
	rb->size = size;
}

/**
 * @brief  向环形缓冲区写入单个字节数据
 * @param  rb   : 环形缓冲区结构体指针
 * @param  data : 待写入的1字节数据
 * @retval true : 写入成功
 *         false: 缓冲区已满，写入失败
 * @note   利用位运算代替取模运算，仅支持size为2的幂次
 */
bool ring_buffer_write(ring_buffer_t *rb, uint8_t data)
{
	// 计算写入下一个位置，位运算循环寻址
	uint32_t next_in = (rb->in + 1) & (rb->size - 1);

	// 下一个写地址等于读地址，说明缓冲区已满
	if (next_in == rb->out) {
		return false;   // 缓冲区满
	}

	// 数据写入当前写指针位置
	rb->buffer[rb->in] = data;
	// 更新写指针到下一位置
	rb->in = next_in;
	return true;
}

/**
 * @brief  从环形缓冲区读取单个字节数据
 * @param  rb   : 环形缓冲区结构体指针
 * @param  data : 存放读取数据的变量指针
 * @retval true : 读取成功
 *         false: 缓冲区为空，无数据可读
 */
bool ring_buffer_read(ring_buffer_t *rb, uint8_t *data)
{
	// 读写指针相等，缓冲区无数据
	if (rb->in == rb->out) {
		return false;   // 缓冲区空
	}

	// 读取读指针指向的数据
	*data = rb->buffer[rb->out];
	// 更新读指针，循环寻址
	rb->out = (rb->out + 1) & (rb->size - 1);
	return true;
}

/**
 * @brief  获取环形缓冲区当前有效数据个数
 * @param  rb : 环形缓冲区结构体指针
 * @retval 当前缓存中未读取的字节数量
 */
uint32_t ring_buffer_available(ring_buffer_t *rb)
{
	// 位运算计算有效数据长度，自动处理指针回绕
	return (rb->in - rb->out) & (rb->size - 1);
}

/**
 * @brief  清空重置环形缓冲区
 * @param  rb : 环形缓冲区结构体指针
 * @retval 无
 * @note   仅重置读写指针，不清空缓存数组内存
 */
void ring_buffer_reset(ring_buffer_t *rb)
{
	// 写指针归零
	rb->in = 0;
	// 读指针归零
	rb->out = 0;
}

