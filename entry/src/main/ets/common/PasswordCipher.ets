import { util } from '@kit.ArkTS';

/**
 * 密码可逆加密存储（第四类安全要求，演示级方案）：
 * - XOR 轮转密钥 + Base64 编码，存储值带 enc1: 版本前缀
 * - 兼容旧明文数据：无前缀的存量密码按明文原样返回，升级后首次重置/注册自动转为密文
 * - 演示环境无安全芯片/密钥库，正式产品应替换为 AssetStore 等安全存储
 */
const CIPHER_PREFIX: string = 'enc1:';
const XOR_KEYS: number[] = [0x5A, 0x3C, 0x7E, 0x21, 0x64, 0x4B];

export class PasswordCipher {
  public static encrypt(plain: string): string {
    if (plain.length === 0) {
      return '';
    }
    const encoder = util.TextEncoder.create();
    const bytes = encoder.encodeInto(plain);
    const xored = new Uint8Array(bytes.length);
    for (let idx = 0; idx < bytes.length; idx++) {
      xored[idx] = bytes[idx] ^ XOR_KEYS[idx % XOR_KEYS.length];
    }
    const encoded = new util.Base64Helper().encodeToStringSync(xored);
    return CIPHER_PREFIX + encoded;
  }

  // 解密失败或无前缀（旧明文）时：前者返回空串（视为密码失效），后者原样返回
  public static decrypt(stored: string): string {
    if (stored.length === 0) {
      return '';
    }
    if (stored.indexOf(CIPHER_PREFIX) !== 0) {
      return stored;
    }
    try {
      const bytes = new util.Base64Helper().decodeSync(stored.substring(CIPHER_PREFIX.length));
      const plainBytes = new Uint8Array(bytes.length);
      for (let idx = 0; idx < bytes.length; idx++) {
        plainBytes[idx] = bytes[idx] ^ XOR_KEYS[idx % XOR_KEYS.length];
      }
      return util.TextDecoder.create('utf-8').decodeToString(plainBytes);
    } catch (err) {
      return '';
    }
  }
}
