from build_versioned_release import build
import json
if __name__ == '__main__':
    print(json.dumps(build()))
