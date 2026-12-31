/* =========================================================
   RT-LINE 键盘中心 · VIA 协议客户端（浏览器端，零依赖）
   ---------------------------------------------------------
   协议依据（已核对源码，非凭记忆）：
     QMK quantum/via.h  → VIA_PROTOCOL_VERSION 0x000D、命令码 enum via_command_id
     QMK quantum/via.c  → 报文布局：uint8_t *command_data = &(data[1])
                          get_keycode:  data[1]=layer data[2]=row data[3]=col
                                        应答 data[4]=keycode>>8  data[5]=keycode&0xFF
                          set_keycode:  data[1]=layer data[2]=row data[3]=col
                                        data[4]=hi data[5]=lo
    报文固定 32 字节（RAW_EPSIZE），report ID 0。

   用法：
     const via = new RTVia.ViaClient(new RTVia.WebHIDTransport(hidDevice));
     const proto = await via.protocolVersion();   // 0x000D
     const map   = await via.getKeymap(0, 6, 16); // Uint16Array(96)

   无真机时可换 MockTransport 跑通全链路：
     new RTVia.ViaClient(new RTVia.MockTransport())
   ========================================================= */
(function (global) {
  'use strict';

  var REPORT_SIZE = 32;

  /* 命令码：QMK quantum/via.h  enum via_command_id */
  var CMD = {
    GET_PROTOCOL_VERSION: 0x01,
    GET_KEYBOARD_VALUE:   0x02,
    SET_KEYBOARD_VALUE:   0x03,
    KEYMAP_GET_KEYCODE:   0x04,
    KEYMAP_SET_KEYCODE:   0x05,
    KEYMAP_RESET:         0x06,
    CUSTOM_SET_VALUE:     0x07,
    CUSTOM_GET_VALUE:     0x08,
    CUSTOM_SAVE:          0x09,
    EEPROM_RESET:         0x0A,
    BOOTLOADER_JUMP:      0x0B,
    MACRO_GET_COUNT:      0x0C,
    MACRO_GET_BUFFER_SIZE:0x0D,
    MACRO_GET_BUFFER:     0x0E,
    MACRO_SET_BUFFER:     0x0F,
    MACRO_RESET:          0x10,
    GET_LAYER_COUNT:      0x11,
    KEYMAP_GET_BUFFER:    0x12,
    KEYMAP_SET_BUFFER:    0x13,
    ENCODER_GET:          0x14,
    ENCODER_SET:          0x15,
    UNHANDLED:            0xFF
  };

  /* enum via_keyboard_value_id */
  var KB_VALUE = {
    UPTIME:              0x01,
    LAYOUT_OPTIONS:      0x02,
    SWITCH_MATRIX_STATE: 0x03,
    FIRMWARE_VERSION:    0x04,
    DEVICE_INDICATION:   0x05,
    KEYCODES_VERSION:    0x06
  };

  function u16(hi, lo){ return ((hi & 0xFF) << 8) | (lo & 0xFF); }
  function u32(b, i){ return (((b[i] & 0xFF) << 24) | ((b[i+1] & 0xFF) << 16) | ((b[i+2] & 0xFF) << 8) | (b[i+3] & 0xFF)) >>> 0; }

  /* ---------------------------------------------------------
     真机通道：WebHID
     inputreport 事件是异步的，必须串行问答：同一时刻只允许一个
     请求在等应答，否则多个并发会互相吃掉对方的报文。
     --------------------------------------------------------- */
  function WebHIDTransport(device){
    this.device = device;
    this._waiter = null;
    this._bound = this._onReport.bind(this);
    device.addEventListener('inputreport', this._bound);
  }

  WebHIDTransport.prototype._onReport = function (e) {
    if (!this._waiter) return;
    var w = this._waiter;
    this._waiter = null;
    var d = e.data;
    var buf = new Uint8Array(REPORT_SIZE);
    buf.set(new Uint8Array(d.buffer, d.byteOffset, Math.min(d.byteLength, REPORT_SIZE)));
    w.resolve(buf);
  };

  WebHIDTransport.prototype.send = function (bytes) {
    var self = this;
    var dev = this.device;
    return new Promise(function (resolve, reject) {
      if (!dev || !dev.opened) { reject(new Error('DeviceNotOpen')); return; }
      if (self._waiter) { reject(new Error('Busy')); return; }
      var settled = false;
      var timer = setTimeout(function () {
        if (settled) return;
        settled = true;
        self._waiter = null;
        reject(new Error('Timeout'));
      }, 1200);
      self._waiter = {
        resolve: function (buf) {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          resolve(buf);
        }
      };
      var data = new Uint8Array(REPORT_SIZE);
      for (var i = 0; i < bytes.length && i < REPORT_SIZE; i++) data[i] = bytes[i] & 0xFF;
      dev.sendReport(0, data).catch(function (err) {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        self._waiter = null;
        reject(err);
      });
    });
  };

  WebHIDTransport.prototype.close = function () {
    if (this.device && this._bound) this.device.removeEventListener('inputreport', this._bound);
    this._waiter = null;
  };

  /* ---------------------------------------------------------
     模拟通道：无真机时跑通全链路（?mock=1）
     行为对齐 via.c：同样的字节布局、同样的应答位置。
     --------------------------------------------------------- */
  function MockTransport(opts){
    opts = opts || {};
    this.rows = opts.rows || 6;
    this.cols = opts.cols || 16;
    this.layers = opts.layers || 2;
    this.proto = opts.proto || 0x000D;
    this.fw = opts.fw || 0x00010002;
    var n = this.rows * this.cols * this.layers;
    this.keymap = new Uint16Array(n);
    /* 填一份像样的默认层：字母区 A..Z，其余留 KC_NO */
    for (var i = 0; i < this.rows * this.cols; i++) {
      this.keymap[i] = i < 26 ? (0x04 + i) : 0x0000;
    }
    for (var j = this.rows * this.cols; j < n; j++) this.keymap[j] = 0x0001; // 上层透明
  }

  MockTransport.prototype.send = function (bytes) {
    var self = this;
    return new Promise(function (resolve) {
      setTimeout(function () {
        var out = new Uint8Array(REPORT_SIZE);
        var cmd = bytes[0];
        switch (cmd) {
          case CMD.GET_PROTOCOL_VERSION:
            out[1] = (self.proto >> 8) & 0xFF;
            out[2] = self.proto & 0xFF;
            break;
          case CMD.GET_KEYBOARD_VALUE:
            if (bytes[1] === KB_VALUE.FIRMWARE_VERSION) {
              out[2] = (self.fw >>> 24) & 0xFF;
              out[3] = (self.fw >>> 16) & 0xFF;
              out[4] = (self.fw >>> 8) & 0xFF;
              out[5] = self.fw & 0xFF;
            } else if (bytes[1] === KB_VALUE.SWITCH_MATRIX_STATE) {
              out[2] = bytes[2] || 0;
              out[3] = 0x01; out[4] = 0x00; out[5] = 0x00; out[6] = 0x00;
            } else {
              out[0] = CMD.UNHANDLED;
            }
            break;
          case CMD.GET_LAYER_COUNT:
            out[1] = self.layers;
            break;
          case CMD.KEYMAP_GET_KEYCODE: {
            var idx = ((bytes[1] * self.rows) + bytes[2]) * self.cols + bytes[3];
            var kc = (idx >= 0 && idx < self.keymap.length) ? self.keymap[idx] : 0;
            out[4] = (kc >> 8) & 0xFF;
            out[5] = kc & 0xFF;
            break;
          }
          case CMD.KEYMAP_SET_KEYCODE: {
            var i2 = ((bytes[1] * self.rows) + bytes[2]) * self.cols + bytes[3];
            if (i2 >= 0 && i2 < self.keymap.length) self.keymap[i2] = u16(bytes[4], bytes[5]);
            break;
          }
          case CMD.KEYMAP_RESET: {
            for (var k = 0; k < self.keymap.length; k++) {
              self.keymap[k] = (k % (self.rows * self.cols)) < 26 ? (0x04 + (k % (self.rows * self.cols))) : 0x0000;
            }
            break;
          }
          case CMD.KEYMAP_GET_BUFFER: {
            var off = u16(bytes[1], bytes[2]);
            var size = bytes[3];
            for (var b = 0; b < size; b++) {
              var byteIdx = (off + b) >> 1;
              out[4 + b] = (off + b) % 2 === 0
                ? ((self.keymap[byteIdx] || 0) >> 8) & 0xFF
                : (self.keymap[byteIdx] || 0) & 0xFF;
            }
            break;
          }
          default:
            out[0] = CMD.UNHANDLED;
        }
        resolve(out);
      }, 12);
    });
  };

  MockTransport.prototype.close = function () {};

  /* ---------------------------------------------------------
     协议客户端：把字节布局收在这里，UI 只调方法
     --------------------------------------------------------- */
  function ViaClient(transport){
    this.t = transport;
    this.proto = null;
    this.layers = null;
    this.rows = null;
    this.cols = null;
  }

  /* 0x01：应答 data[1]=hi data[2]=lo */
  ViaClient.prototype.protocolVersion = async function () {
    var r = await this.t.send([CMD.GET_PROTOCOL_VERSION]);
    if (r[0] === CMD.UNHANDLED) throw new Error('固件未实现 VIA 协议');
    this.proto = u16(r[1], r[2]);
    return this.proto;
  };

  /* 0x02 + value_id 0x04：4 字节大端 */
  ViaClient.prototype.firmwareVersion = async function () {
    var r = await this.t.send([CMD.GET_KEYBOARD_VALUE, KB_VALUE.FIRMWARE_VERSION]);
    if (r[0] === CMD.UNHANDLED) throw new Error('固件未上报固件版本');
    return u32(r, 2);
  };

  /* 0x11：层数 */
  ViaClient.prototype.layerCount = async function () {
    var r = await this.t.send([CMD.GET_LAYER_COUNT]);
    if (r[0] === CMD.UNHANDLED) throw new Error('固件未上报层数');
    this.layers = r[1];
    return this.layers;
  };

  /* 0x04：单键读取 */
  ViaClient.prototype.getKeycode = async function (layer, row, col) {
    var r = await this.t.send([CMD.KEYMAP_GET_KEYCODE, layer, row, col]);
    if (r[0] === CMD.UNHANDLED) throw new Error('固件未实现读键位');
    return u16(r[4], r[5]);
  };

  /* 0x05：单键写入（写入即落 EEPROM，由固件负责） */
  ViaClient.prototype.setKeycode = async function (layer, row, col, keycode) {
    var r = await this.t.send([CMD.KEYMAP_SET_KEYCODE, layer, row, col,
      (keycode >> 8) & 0xFF, keycode & 0xFF]);
    if (r[0] === CMD.UNHANDLED) throw new Error('固件未实现写键位');
    return true;
  };

  /* 0x06：整层恢复默认（危险操作，调用方须二次确认） */
  ViaClient.prototype.resetKeymap = async function () {
    var r = await this.t.send([CMD.KEYMAP_RESET]);
    if (r[0] === CMD.UNHANDLED) throw new Error('固件未实现恢复默认');
    return true;
  };

  /* 逐键读满一层：rows × cols 个 uint16 */
  ViaClient.prototype.getKeymap = async function (layer, rows, cols) {
    var out = new Uint16Array(rows * cols);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        out[r * cols + c] = await this.getKeycode(layer, r, c);
      }
    }
    return out;
  };

  /* 握手：一次性拿齐设备参数，任一失败单独记错，不阻断其余项 */
  ViaClient.prototype.handshake = async function () {
    var info = { proto: null, fw: null, layers: null, errors: [] };
    try { info.proto = await this.protocolVersion(); }
    catch (e) { info.errors.push('协议版本：' + e.message); }
    try { info.fw = await this.firmwareVersion(); }
    catch (e) { info.errors.push('固件版本：' + e.message); }
    try { info.layers = await this.layerCount(); }
    catch (e) { info.errors.push('层数：' + e.message); }
    return info;
  };

  global.RTVia = {
    CMD: CMD,
    KB_VALUE: KB_VALUE,
    REPORT_SIZE: REPORT_SIZE,
    ViaClient: ViaClient,
    WebHIDTransport: WebHIDTransport,
    MockTransport: MockTransport,
    PROTOCOL_VERSION: 0x000D
  };
})(window);
