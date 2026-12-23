#!/system/bin/sh
# SMS sending diagnostics (read-only). Shows the SMS setup, then records the log
# while you send ONE SMS that fails, then filters it.
#
# Run as root (Termux):
#   su -c "sh /sdcard/Download/sms_diag.sh"
# When it says "GUI 1 SMS", send ONE message and wait ~20 s.

OUT=/sdcard/Download/sms_diag.txt
TMP=/data/local/tmp/sms_diag_full.log
WAIT="${1:-45}"

logcat -G 16M 2>/dev/null
logcat -c 2>/dev/null
logcat -b all -v threadtime > "$TMP" 2>&1 &
LP=$!
T0="$(date +%T)"
echo "Bat dau $T0. GUI 1 SMS BAY GIO (cai bi loi). Con ${WAIT} giay..."
sleep "$WAIT"
kill "$LP" 2>/dev/null
echo "Dang thu thap..."
sec() { echo; echo "===== $* ====="; }
SMSAPP="$(settings get secure sms_default_application 2>/dev/null)"

{
  echo "sms_diag start=$T0 end=$(date +%T) lines=$(wc -l < "$TMP")"
  echo "model=$(getprop ro.product.model) fp=$(getprop ro.build.fingerprint)"

  sec "default SMS app"
  echo "secure.sms_default_application=$SMSAPP"
  cmd role get-role-holders android.app.role.SMS 2>&1 | head -n 3

  sec "SMS-related packages"
  pm list packages 2>/dev/null | grep -i -E 'messag|mms|sms|rcs|\.ims|imsservice|telephony' | head -n 40

  sec "default SMS app permissions"
  [ -n "$SMSAPP" ] && [ "$SMSAPP" != "null" ] && dumpsys package "$SMSAPP" 2>/dev/null \
    | grep -E 'SEND_SMS|READ_SMS|RECEIVE_SMS|RECEIVE_MMS|READ_PHONE|granted=false|versionName' | head -n 30

  sec "SIM / operator / IMS props"
  getprop | grep -i -E 'gsm\.(sim|operator|network|version)|ims|volte|vilte|wfc|rcs|ril\.(ecclist|sim)|ro\.telephony|persist\.(vendor\.)?(radio|mtk)|mtk_ims|ro\.vendor\.mtk' | head -n 80

  sec "telephony registry (service state)"
  dumpsys telephony.registry 2>/dev/null | grep -E 'mServiceState|mDataConnectionState|mCallState' | cut -c1-300 | head -n 12

  sec "SMS service dump"
  dumpsys isms 2>&1 | head -n 40

  sec "SMS lines during the send"
  grep -E 'SmsDispatcher|SmsController|SmsManager|ImsSms|GsmSMS|CdmaSMS|IccSms|SmsUsage|SmsApplication|SEND_SMS|sendText|sendMultipart|SMSC|smsc|SMS_SEND|SmsTracker|sentIntent|RESULT_ERROR|MessageSender|MmsService|RcsMessag|SmsReceiverService|SendMessageManager' "$TMP" | head -n 500

  sec "RIL / radio errors"
  grep -E 'RILJ.*(SEND_SMS|SMS)|RIL_REQUEST_SEND_SMS|GENERIC_FAILURE|INVALID_SMSC|SMS_SEND_FAIL|NO_SMS|MODEM_ERR|SIM_ABSENT|FDN|CHECK_FAIL|SmsCb' "$TMP" | head -n 150

  sec "default SMS app log (by name)"
  [ -n "$SMSAPP" ] && grep -F "$SMSAPP" "$TMP" | head -n 200

  sec "crashes"
  grep -n -A30 -E 'FATAL EXCEPTION|Fatal signal|am_crash|am_proc_died' "$TMP" | head -n 200
} > "$OUT" 2>&1

rm -f "$TMP"
echo "Xong: $OUT ($(wc -c < "$OUT") bytes)"
echo "Gui file nay cho minh."
