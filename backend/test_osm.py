import requests

def test_osm():
    query = """
    [out:json][timeout:25];
    (
      node["amenity"="hospital"](around:50000,13.0827,80.2707);
    );
    out center 100;
    """
    try:
        headers = {'User-Agent': 'SmartQueueApp/1.0'}
        # test 1
        r = requests.post("https://overpass-api.de/api/interpreter", data={'data': query}, headers=headers)
        print(f"Test 1: {r.status_code}")
        if r.status_code == 200:
            print(f"Test 1 got {len(r.json().get('elements', []))}")
            
    except Exception as e:
        print(f"Error: {e}")

test_osm()
