# Troubleshooting Guide

[中文](./TROUBLESHOOTING.md)

## Table of Contents
- [FAQ](#faq)
- [Error Codes](#error-codes)
- [Log Analysis](#log-analysis)
- [Performance Issues](#performance-issues)
- [Debug Tips](#debug-tips)

---

## FAQ

### Q1: "Save failed: column name not found"

**Cause**: Column names in the Feishu bitable don't match the field mappings in settings.

**Solution**:
1. Open the Feishu bitable and note the **exact column names** (watch for spaces and punctuation)
2. Open OrderCapture → Settings → Field Mapping
3. Ensure column names are **exactly identical**
4. Test the connection

### Q2: "Save failed: permission denied"

**Cause**: The Feishu bot doesn't have edit permission.

**Solution**:
1. Open the Feishu bitable
2. Click `...` in the top-right corner → `Add document app`
3. Find your bot and add it
4. Set permission to **Editable**

### Q3: "Upload failed: App Token does not exist"

**Cause**: App Token is misconfigured.

**Solution**:
1. App Token should start with `bas...`
2. It is **not** the Table ID (which starts with `tbl...`)
3. Enter the correct App Token in settings

### Q4: App crashes after screenshot

**Cause**: Fixed in the latest version.

**Solution**:
1. Ensure you're running the latest version
2. If the issue persists, check the log file
3. Provide the log to the developer

### Q5: Cannot recognize username / order ID

**Cause**: AI prompt needs optimization, or the screenshot is unclear.

**Solution**:
1. Ensure the screenshot contains complete order information
2. Enable debug mode to view the raw AI response
3. Check `📝 AI原始响应` in the logs
4. If failures persist, consider switching AI models

### Q6: Username recognized as "Click to add note"

**Cause**: Prompt issue in early versions. Fixed.

**Solution**:
1. Update to the latest version
2. Using **Qwen** (`qwen3-vl-flash`) as the primary AI yields better results

### Q7: New messages keep scrolling during frozen screenshot

**Cause**: Screen was captured after the overlay appeared instead of before.

**Solution**:
1. Ensure you're on the latest version (fixed)
2. The latest version captures the screen **before** displaying the overlay

---

## Error Codes

### Network Errors

**Timeout**
```
Error: The request timed out
```
- Check network connection
- The AI service may be slow; try again later

**Connection Failure**
```
Error: Could not connect to the server
```
- Check network connection
- Ensure both the AI API and Feishu API are reachable

### Feishu API Errors

**Error 1254035**
```
Save failed: column name not found
```
→ Check field mapping — column names must match exactly

**Error 1254001**
```
Save failed: required field missing
```
→ The bitable has required columns that are not enabled in settings

**Error 1254603**
```
Save failed: permission denied
```
→ The bot needs edit permission

### AI Recognition Errors

**Invalid Order ID Format**
```
⚠️ 订单号格式校验失败，AI返回: xxx
```
- The AI returned an invalid order ID (not P + 18 digits)
- Check if the screenshot is clear
- If this happens repeatedly, use manual input

**Primary/Secondary AI Mismatch**
```
订单号不一致，需手动确认
```
- The two AIs returned different order IDs
- Verify manually
- You may need to adjust the screenshot region

---

## Log Analysis

### Log Location
```
~/Library/Application Support/OrderCapture/order_capture.log
```

### Key Log Markers

**Normal Flow**:
```
[timestamp] Processing screenshot...
[timestamp] 🤖 主AI: xxx | 模型: xxx
[timestamp] ⏱️ 主AI处理耗时: X.XX秒
[timestamp] AI Analysis done. User: xxx, Order: xxx
[timestamp] 🔄 辅助AI验证中...
[timestamp] ⏱️ 辅助AI处理耗时: X.XX秒
[timestamp] Image uploaded to Feishu. Token: xxx
[timestamp] Record created successfully
[timestamp] ⏱️ 总处理耗时: X.XX秒
```

**Error Markers**:
- `❌` — Error
- `⚠️` — Warning
- `🔧` — Debug mode

### Common Log Issues

**Timeout**:
```
The request timed out
```
→ Slow network or slow AI service response

**Parse Failure**:
```
❌ AI请求失败 (HTTP 500)
```
→ AI service error; try again later

**Coordinate Error**:
```
📐 裁剪坐标转换: 原始坐标: [x, y, w, h]
```
→ Check if the AI-returned `box_2d` values are reasonable

---

## Performance Issues

### Slow Processing

**Normal Latency**:
- Primary AI: 1–3 seconds
- Secondary AI: 0.5–2 seconds
- Total: 3–6 seconds

**If over 10 seconds**:
1. Check network connection
2. Try switching AI models
3. Check logs to identify the bottleneck

### High Memory Usage

**Normal**: 50–150 MB

**If over 500 MB**:
1. Restart the app
2. Check for excessive history records (clean up old entries)
3. Update to the latest version (memory management optimized)

### App Unresponsive

**Possible Causes**:
- Network request hung (timeout protection is built in)
- Frozen window not closed (auto-closes after 2 minutes)

**Solution**:
1. Force quit and restart
2. Check logs to find where it's stuck
3. Update to the latest version

---

## Debug Tips

### 1. Enable Debug Mode
Settings → Debug Mode → Enable

**Effects**:
- Skips duplicate detection — allows repeated testing
- Retains Feishu uploads for inspecting image cropping
- Shows debug marker in notifications

### 2. View Full Logs
Settings → Log Management → View Logs

**Look for**:
- Raw AI responses
- Coordinate conversion process
- Error stack traces

### 3. Test Feishu Connection
Settings → Feishu Config → Test Connection

**Verify**:
- Token is valid
- Bitable permissions are sufficient
- Field mapping is correct

### 4. Manually Verify AI Results
Check the log for:
```
📝 AI原始响应: {...}
```

Confirm whether the AI correctly identified:
- Username
- Order ID
- Image bounding box coordinates

---

## Contact Support

If none of the above resolves your issue:

1. **Gather information**:
   - Log file (`~/Library/Application Support/OrderCapture/order_capture.log`)
   - Screenshot sample
   - Error message

2. **Contact the developer** with the above information

---

**Tip**: Most issues can be quickly diagnosed by checking the logs!
