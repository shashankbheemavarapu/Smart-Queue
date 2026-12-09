import os
import re

lib_path = r'd:\Antigravity\smart_queue\lib'
file_map = {}

# Build map of filename -> relative path from lib
for root, dirs, files in os.walk(lib_path):
    for file in files:
        if file.endswith('.dart'):
            rel_path = os.path.relpath(os.path.join(root, file), lib_path)
            file_map[file] = rel_path.replace('\\', '/')

# Match any import that ends with double slash and a filename
# e.g., import '../..//app_colors.dart';
bad_pattern = re.compile(r"import\s+['\"](?:.*?//)([^'\"]+)['\"];")

for root, dirs, files in os.walk(lib_path):
    for file in files:
        if file.endswith('.dart'):
            filepath = os.path.join(root, file)
            try:
                with open(filepath, 'r', encoding='utf-8') as f:
                    content = f.read()
            except Exception as e:
                continue
            
            def replacer(match):
                filename = match.group(1)
                if filename in file_map:
                    return f"import 'package:smart_queue/{file_map[filename]}';"
                return match.group(0)
            
            new_content = bad_pattern.sub(replacer, content)
            
            if new_content != content:
                with open(filepath, 'w', encoding='utf-8') as f:
                    f.write(new_content)
                print(f'Fixed {filepath}')
