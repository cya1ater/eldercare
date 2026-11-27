import config from '../config.js';
import { parseIotEventTime } from '../lib/time.js';

const TOKEN_CACHE_MS = 50 * 60 * 1000;

function readNumber(source, key, fallback) {
  const value = source[key];
  if (typeof value === 'number' && Number.isFinite(value)) return value;
  if (typeof value === 'string' && value.trim() !== '') {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) return parsed;
  }
  return fallback;
}

function hasNumber(source, key) {
  const value = source[key];
  if (typeof value === 'number') return Number.isFinite(value);
  if (typeof value === 'string' && value.trim() !== '') return Number.isFinite(Number(value));
  return false;
}

function readFlag(source, key, fallback) {
  const value = source[key];
  if (typeof value === 'boolean') return value;
  if (typeof value === 'number' && Number.isFinite(value)) return value !== 0;
  if (typeof value === 'string') {
    const normalized = value.trim().toLowerCase();
    if (['1', 'on', 'true'].includes(normalized)) return true;
    if (['0', 'off', 'false'].includes(normalized)) return false;
  }
  return fallback;
}

function hasFlag(source, key) {
  const value = source[key];
  if (typeof value === 'boolean') return true;
  if (typeof value === 'number' && Number.isFinite(value)) return true;
  if (typeof value === 'string') {
    return ['1', '0', 'on', 'off', 'true', 'false'].includes(value.trim().toLowerCase());
  }
  return false;
}

function hasMotionState(source) {
  const value = source.motionDetected;
  if (typeof value === 'boolean') return true;
  if (typeof value === 'number') return value === 0 || value === 1;
  if (typeof value === 'string') {
    return ['1', '0', 'on', 'off', 'true', 'false'].includes(value.trim().toLowerCase());
  }
  return false;
}

function parseMotionTimestamp(source) {
  const value = source.motionDetected;
  if (typeof value === 'boolean') return 0;
  if (typeof value === 'number') {
    if (value > 100000000000) return value;
    if (value > 1000000000) return value * 1000;
    return 0;
  }
  if (typeof value === 'string') {
    const text = value.trim();
    if (['1', 'true', 'on', '0', 'false', 'off'].includes(text.toLowerCase())) return 0;
    const numeric = Number(text);
    if (Number.isFinite(numeric)) {
      if (numeric > 100000000000) return numeric;
      if (numeric > 1000000000) return numeric * 1000;
      return 0;
    }
    const compact = parseIotEventTime(text);
    if (compact > 0) return compact;
    const parsed = new Date(text).getTime();
    if (!Number.isNaN(parsed) && parsed > 0) return parsed;
  }
  return 0;
}

export function parseShadow(payload, serviceId) {
  const entries = Array.isArray(payload?.shadow) ? payload.shadow : [];
  const entry = entries.find((item) => item?.service_id === serviceId && item?.reported);
  if (!entry || typeof entry.reported?.properties !== 'object' || entry.reported.properties === null) {
    return null;
  }
  const properties = entry.reported.properties;
  // 兼容旧属性名；当前板端上报使用 doorOpen / sosHelper / SmokeDetected
  const doorProperty = hasFlag(properties, 'doorOpen') ? 'doorOpen' : 'door_front';
  const sosProperty = hasFlag(properties, 'sosHelper') ? 'sosHelper' : 'sos';
  // 烟感状态真实属性名为 SmokeDetected（华为云烟感上报）；烟感电量为 SmokeBattary（板端既有拼写），
  // 兼容历史 smokeDetected / smoke 写法与正确拼写 SmokeBattery。
  const smokeProperty = hasFlag(properties, 'SmokeDetected') ? 'SmokeDetected'
    : (hasFlag(properties, 'smokeDetected') ? 'smokeDetected' : 'smoke');
  const smokeBatteryProperty = hasNumber(properties, 'SmokeBattary') ? 'SmokeBattary'
    : (hasNumber(properties, 'SmokeBattery') ? 'SmokeBattery' : '');
  // 门磁电量 DoorBattary / 求助按钮电量 SosBattary（板端既有拼写），兼容正确拼写 DoorBattery / SosBattery。
  const doorBatteryProperty = hasNumber(properties, 'DoorBattary') ? 'DoorBattary'
    : (hasNumber(properties, 'DoorBattery') ? 'DoorBattery' : '');
  const sosBatteryProperty = hasNumber(properties, 'SosBattary') ? 'SosBattary'
    : (hasNumber(properties, 'SosBattery') ? 'SosBattery' : '');
  const eventTimeText = typeof entry.reported.event_time === 'string' ? entry.reported.event_time : '';
  const props = {
    eventTimeText,
    reportMs: parseIotEventTime(eventTimeText),
    rawProperties: properties,
    temperature: 0,
    temperatureAvailable: hasNumber(properties, 'temperature'),
    humidity: 0,
    humidityAvailable: hasNumber(properties, 'humidity'),
    lastActivityMs: 0,
    motionTimestampAvailable: false,
    motionDetected: false,
    motionStateAvailable: hasMotionState(properties),
    doorFrontOpened: readFlag(properties, doorProperty, false),
    doorFrontAvailable: hasFlag(properties, doorProperty),
    doorKitchenOpened: readFlag(properties, 'door_kitchen', false),
    doorKitchenAvailable: hasFlag(properties, 'door_kitchen'),
    sosPressed: readFlag(properties, sosProperty, false),
    sosAvailable: hasFlag(properties, sosProperty),
    smokeAlarm: readFlag(properties, smokeProperty, false),
    smokeAvailable: hasFlag(properties, smokeProperty),
    smokeProperty,
    smokeBatteryProperty,
    smokeBatteryAvailable: smokeBatteryProperty !== '',
    smokeBatteryPercent: smokeBatteryProperty === '' ? 0 : readNumber(properties, smokeBatteryProperty, 0),
    doorBatteryProperty,
    doorBatteryAvailable: doorBatteryProperty !== '',
    doorBatteryPercent: doorBatteryProperty === '' ? 0 : readNumber(properties, doorBatteryProperty, 0),
    sosBatteryProperty,
    sosBatteryAvailable: sosBatteryProperty !== '',
    sosBatteryPercent: sosBatteryProperty === '' ? 0 : readNumber(properties, sosBatteryProperty, 0),
    gasAlarm: readFlag(properties, 'gasDetected', readFlag(properties, 'gas', false)),
    gasAvailable: hasFlag(properties, 'gasDetected') || hasFlag(properties, 'gas'),
    sirenOn: readFlag(properties, 'siren', false),
    sirenAvailable: hasFlag(properties, 'siren'),
    batteryPercent: readNumber(properties, 'battery', 100),
    online: readFlag(properties, 'online', true),
    onlineAvailable: hasFlag(properties, 'online')
  };
  props.temperature = readNumber(properties, 'temperature', 0);
  props.humidity = readNumber(properties, 'humidity', 0);
  const lastActivity = readNumber(properties, 'last_activity', 0);
  props.lastActivityMs = lastActivity > 0 ? lastActivity : parseMotionTimestamp(properties);
  props.motionTimestampAvailable = props.lastActivityMs > 0;
  props.motionDetected = readFlag(properties, 'motionDetected', false);
  return props;
}

class IotdaClient {
  constructor() {
    this.token = '';
    this.tokenExpireAt = 0;
  }

  get configured() {
    return config.iotda.configured;
  }

  async fetchToken(force = false) {
    if (!force && this.token !== '' && Date.now() < this.tokenExpireAt) {
      return this.token;
    }
    const body = {
      auth: {
        identity: {
          methods: ['password'],
          password: {
            user: {
              name: config.iotda.iamUser,
              password: config.iotda.iamPassword,
              domain: { name: config.iotda.iamDomain }
            }
          }
        },
        scope: { project: { name: config.iotda.projectName } }
      }
    };
    const response = await fetch(config.iotda.iamUrl, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(10000)
    });
    if (response.status !== 200 && response.status !== 201) {
      throw new Error(`IAM 认证失败，HTTP ${response.status}`);
    }
    const token = response.headers.get('x-subject-token') ?? '';
    if (token === '') {
      throw new Error('IAM 响应缺少 X-Subject-Token');
    }
    this.token = token;
    this.tokenExpireAt = Date.now() + TOKEN_CACHE_MS;
    return token;
  }

  async fetchShadow() {
    const token = await this.fetchToken();
    const url = `${config.iotda.endpoint}/v5/iot/${config.iotda.projectId}/devices/${config.iotda.deviceId}/shadow`;
    const response = await fetch(url, {
      method: 'GET',
      headers: {
        'X-Auth-Token': token,
        'Instance-Id': config.iotda.instanceId,
        'Content-Type': 'application/json'
      },
      signal: AbortSignal.timeout(10000)
    });
    const text = await response.text();
    if (response.status !== 200) {
      throw new Error(`设备影子查询失败，HTTP ${response.status}: ${text.slice(0, 200)}`);
    }
    let payload;
    try {
      payload = JSON.parse(text);
    } catch {
      throw new Error('设备影子响应不是合法 JSON');
    }
    const props = parseShadow(payload, config.iotda.serviceId);
    if (props === null) {
      throw new Error(`设备影子中未找到服务 ${config.iotda.serviceId} 的 reported 属性`);
    }
    return { props, payload, status: response.status };
  }

  clearToken() {
    this.token = '';
    this.tokenExpireAt = 0;
  }
}

export const iotda = new IotdaClient();
