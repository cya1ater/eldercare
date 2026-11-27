/**
 * HuaweiFrame — HarmonyOS 手机设备边框（华为直板机形态）
 *
 * 形态依据：华为 Mate/P 系直板机（居中打孔前摄、无刘海），
 * 状态栏：时间居左（Android/HarmonyOS 惯例），信号/WiFi/电池居右；
 * 底部：HarmonyOS 小白条手势条。
 * 逻辑分辨率参考 390×844。
 *
 * 用法（inline React 原型内）：
 *   <HuaweiFrame time="9:41" battery={86}>
 *     <YourAppContent />   {/* 内容从 top 56 开始渲染，底部留 28 给手势条 */}
 *   </HuaweiFrame>
 *
 * 可选 props：darkStatus（状态栏/手势条用浅色文字）、punchHole（默认 true）
 */

const huaweiFrameStyles = {
  wrapper: {
    display: 'inline-block',
    padding: 10,
    background: 'linear-gradient(160deg, #3a3f46 0%, #14171a 40%, #23272c 100%)',
    borderRadius: 56,
    boxShadow: '0 0 0 2px #0a0c0e, 0 24px 70px rgba(0,0,0,0.35)',
    position: 'relative',
  },
  screen: {
    position: 'relative',
    borderRadius: 46,
    overflow: 'hidden',
    background: '#F1F3F5',
  },
  statusBar: {
    position: 'absolute',
    top: 0,
    left: 0,
    right: 0,
    height: 56,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'space-between',
    padding: '6px 26px 0 26px',
    fontSize: 15,
    fontWeight: 600,
    letterSpacing: '0.2px',
    fontFamily: '"HarmonyOS Sans SC", "HarmonyOS Sans", "MiSans", "PingFang SC", "Microsoft YaHei", sans-serif',
    zIndex: 20,
    pointerEvents: 'none',
  },
  statusRight: {
    display: 'flex',
    alignItems: 'center',
    gap: 7,
  },
  punchHole: {
    position: 'absolute',
    top: 18,
    left: '50%',
    transform: 'translateX(-50%)',
    width: 15,
    height: 15,
    background: '#05070a',
    borderRadius: '50%',
    boxShadow: 'inset 0 0 2px rgba(120,160,255,0.55), 0 0 0 1.5px rgba(0,0,0,0.35)',
    zIndex: 30,
  },
  signalIcon: {
    display: 'flex',
    alignItems: 'flex-end',
    gap: 2,
    height: 11,
  },
  signalBar: {
    width: 3,
    background: 'currentColor',
    borderRadius: 1,
  },
  batteryIcon: {
    width: 25,
    height: 12,
    border: '1.4px solid currentColor',
    borderRadius: 3,
    padding: 1.4,
    position: 'relative',
    opacity: 0.9,
  },
  batteryCap: {
    position: 'absolute',
    top: 3,
    right: -3.4,
    width: 2,
    height: 5.6,
    background: 'currentColor',
    borderRadius: '0 1px 1px 0',
    opacity: 0.9,
  },
  content: {
    position: 'absolute',
    top: 0,
    left: 0,
    right: 0,
    bottom: 0,
    overflow: 'hidden',
  },
  homeIndicator: {
    position: 'absolute',
    bottom: 8,
    left: '50%',
    transform: 'translateX(-50%)',
    width: 132,
    height: 5,
    background: 'rgba(0,0,0,0.28)',
    borderRadius: 999,
    zIndex: 40,
    pointerEvents: 'none',
  },
  homeIndicatorDark: {
    background: 'rgba(255,255,255,0.55)',
  },
};

function HuaweiFrame({
  children,
  width = 390,
  height = 844,
  time = '9:41',
  battery = 86,
  darkStatus = false,
  showStatusBar = true,
  showPunchHole = true,
  showHomeIndicator = true,
  contentScroll = true,
}) {
  const textColor = darkStatus ? 'rgba(255,255,255,0.96)' : 'rgba(0,0,0,0.88)';

  return (
    <div style={huaweiFrameStyles.wrapper}>
      <div style={{
        ...huaweiFrameStyles.screen,
        width,
        height,
      }}>
        {showStatusBar && (
          <div style={{ ...huaweiFrameStyles.statusBar, color: textColor }}>
            <span>{time}</span>
            <div style={huaweiFrameStyles.statusRight}>
              <div style={huaweiFrameStyles.signalIcon}>
                <div style={{ ...huaweiFrameStyles.signalBar, height: 4 }} />
                <div style={{ ...huaweiFrameStyles.signalBar, height: 6 }} />
                <div style={{ ...huaweiFrameStyles.signalBar, height: 8.5 }} />
                <div style={{ ...huaweiFrameStyles.signalBar, height: 11 }} />
              </div>
              <svg width="15" height="11" viewBox="0 0 16 12" fill="none" style={{ color: textColor }}>
                <path d="M8 11.5a1 1 0 100-2 1 1 0 000 2z" fill="currentColor" />
                <path d="M3 7.5a7 7 0 0110 0" stroke="currentColor" strokeWidth="1.3" fill="none" strokeLinecap="round" />
                <path d="M1 4.5a11 11 0 0114 0" stroke="currentColor" strokeWidth="1.3" fill="none" strokeLinecap="round" opacity="0.7" />
              </svg>
              <span style={{ fontSize: 12.5, fontWeight: 500 }}>{battery}</span>
              <div style={huaweiFrameStyles.batteryIcon}>
                <div style={{
                  width: `${battery}%`,
                  height: '100%',
                  background: 'currentColor',
                  borderRadius: 1,
                  opacity: 0.95,
                }} />
                <div style={huaweiFrameStyles.batteryCap} />
              </div>
            </div>
          </div>
        )}

        {showPunchHole && <div style={huaweiFrameStyles.punchHole} />}

        <div style={{
          ...huaweiFrameStyles.content,
          overflowY: contentScroll ? 'auto' : 'hidden',
          scrollbarWidth: 'none',
        }}>
          {children}
        </div>

        {showHomeIndicator && (
          <div style={{
            ...huaweiFrameStyles.homeIndicator,
            ...(darkStatus ? huaweiFrameStyles.homeIndicatorDark : {}),
          }} />
        )}
      </div>
    </div>
  );
}

if (typeof window !== 'undefined') {
  window.HuaweiFrame = HuaweiFrame;
}
