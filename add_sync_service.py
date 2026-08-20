import re

pbxproj_path = "ankiHelper.xcodeproj/project.pbxproj"

with open(pbxproj_path, 'r') as f:
    content = f.read()

if "LocalAnkiSyncService.swift" not in content:
    file_ref_id = "FF2233445566778899AABBCC"
    build_file_id = "FF2233445566778899AABBDD"
    
    build_file_section = re.search(r'/\* Begin PBXBuildFile section \*/\n', content)
    if build_file_section:
        content = content[:build_file_section.end()] + f"\t\t{build_file_id} /* LocalAnkiSyncService.swift in Sources */ = {{isa = PBXBuildFile; fileRef = {file_ref_id} /* LocalAnkiSyncService.swift */; }};\n" + content[build_file_section.end():]
        
    file_ref_section = re.search(r'/\* Begin PBXFileReference section \*/\n', content)
    if file_ref_section:
        content = content[:file_ref_section.end()] + f"\t\t{file_ref_id} /* LocalAnkiSyncService.swift */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = LocalAnkiSyncService.swift; sourceTree = \"<group>\"; }};\n" + content[file_ref_section.end():]
        
    group_match = re.search(r'(/\* ankiHelper \*/ = \{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n)', content)
    if group_match:
        content = content[:group_match.end()] + f"\t\t\t\t{file_ref_id} /* LocalAnkiSyncService.swift */,\n" + content[group_match.end():]
        
    sources_match = re.search(r'(/\* Sources \*/ = \{\n\t\t\tisa = PBXSourcesBuildPhase;\n\t\t\tbuildActionMask = [0-9A-Fa-f]+;\n\t\t\tfiles = \(\n)', content)
    if sources_match:
        content = content[:sources_match.end()] + f"\t\t\t\t{build_file_id} /* LocalAnkiSyncService.swift in Sources */,\n" + content[sources_match.end():]
        
    with open(pbxproj_path, 'w') as f:
        f.write(content)
    print("Added LocalAnkiSyncService.swift to pbxproj")
else:
    print("LocalAnkiSyncService.swift already in pbxproj")
