// esbuild 的 inject 机制：把源码里未声明就直接使用的 Buffer 指向 buffer 包实现
export { Buffer } from 'buffer';