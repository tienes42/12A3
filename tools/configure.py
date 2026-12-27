"""Chuyển tệp Firebase tải từ Console sang --dart-define-from-file, chỉ lưu trên máy."""
import json
import plistlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PRIV = ROOT / '.private'
APP = 'com.tienes.lop12a3'


def main():
    PRIV.mkdir(exist_ok=True)
    params = {}
    android = ROOT / 'mobile/android/app/google-services.json'
    ios = ROOT / 'mobile/ios/Runner/GoogleService-Info.plist'
    web = PRIV / 'firebase-web.json'
    projects = set()
    senders = set()
    if android.exists():
        data = json.loads(android.read_text(encoding='utf-8-sig'))
        info = data['project_info']
        target = next(c for c in data['client'] if c['client_info']['android_client_info']['package_name'] == APP)
        params['A3_ANDROID_KEY'] = target['api_key'][0]['current_key']
        params['A3_ANDROID_APP'] = target['client_info']['mobilesdk_app_id']
        projects.add(info['project_id'])
        senders.add(str(info['project_number']))
    if ios.exists():
        data = plistlib.loads(ios.read_bytes())
        if data['BUNDLE_ID'] != APP:
            raise SystemExit('Sai bundle ID cho iOS')
        projects.add(data['PROJECT_ID'])
        senders.add(str(data['GCM_SENDER_ID']))
        params['A3_IOS_KEY'] = data['API_KEY']
        params['A3_IOS_APP'] = data['GOOGLE_APP_ID']
    if web.exists():
        data = json.loads(web.read_text(encoding='utf-8-sig'))
        projects.add(data['projectId'])
        senders.add(str(data['messagingSenderId']))
        params['A3_WEB_APP'] = data['appId']
        params['A3_WEB_KEY'] = data['apiKey']
        params['A3_AUTH_DOMAIN'] = data['authDomain']
    if len(projects) != 1 or len(senders) != 1:
        raise SystemExit('Thiếu cấu hình hoặc các tệp thuộc nhiều dự án khác nhau.')
    params['A3_PROJECT'] = projects.pop()
    params['A3_SENDER'] = senders.pop()
    (PRIV / 'firebase.local.json').write_text(json.dumps(params, indent=2), encoding='utf-8')
    print('Cấu hình sẵn sàng cho ' + ', '.join(p for p in ['ANDROID', 'IOS', 'WEB'] if 'A3_'+p+'_APP' in params))


if __name__ == '__main__':
    main()
