import urllib.request
import json
import urllib.error

url = 'https://seller-analytics-api.wildberries.ru/api/v1/analytics/goods-return?dateFrom=2024-02-01&dateTo=2024-02-28'
headers = {
    'Authorization': 'eyJhbGciOiJFUzI1NiIsImtpZCI6IjIwMjUwOTA0djEiLCJ0eXAiOiJKV1QifQ.eyJhY2MiOjEsImVudCI6MSwiZXhwIjoxNzg0MzM4MTYzLCJpZCI6IjAxOWJjNmZmLTEwN2UtNzM1Yi1iM2Y3LTNkMTc1NzJlMDk2YiIsImlpZCI6MTExMjAxNTgzLCJvaWQiOjEzOTI5MDgsInMiOjIwNTIsInNpZCI6ImM3ZDE0OGQwLWJlNjktNGFjYy05YWI5LTVhY2E2MGRiYWFmNSIsInQiOmZhbHNlLCJ1aWQiOjExMTIwMTU4M30.pYiluwJvlbFHCl1JCS6TNVxb2jSjfvPXabPJ7QqE4w7dsVzsxIPxRmCaL0yMYqt4y4ZQBbxvUfoBJa5tL6di7A'
}

req = urllib.request.Request(url, headers=headers)
try:
    with urllib.request.urlopen(req) as response:
        print('HTTP Status:', response.getcode())
        data = response.read()
        parsed = json.loads(data)
        print('Keys in response:', list(parsed.keys()) if isinstance(parsed, dict) else 'is list')
        if isinstance(parsed, dict) and 'data' in parsed:
            items = parsed['data']
        elif isinstance(parsed, list):
            items = parsed
        else:
            items = []
        
        if items and len(items) > 0:
            print('Keys in first item:', list(items[0].keys()))
            print('First item sample:', json.dumps(items[0], ensure_ascii=False)[:300])
        else:
            print('No items')
except urllib.error.URLError as e:
    print('Error:', e)
    if hasattr(e, 'read'):
        print('Error body:', e.read()[:500])
