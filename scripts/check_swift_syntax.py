#!/usr/bin/env python3
"""Optional grammar-only check. Install tree-sitter==0.27.0 and tree-sitter-swift==0.7.4.
This is not Swift compilation, SDK type checking, macro expansion or XCTest execution.
"""
from pathlib import Path
from tree_sitter import Language, Parser
import tree_sitter_swift

root = Path(__file__).resolve().parents[1]
parser = Parser(Language(tree_sitter_swift.language()))
failed = []
files = sorted(root.rglob('*.swift'))
for path in files:
    tree = parser.parse(path.read_bytes())
    if tree.root_node.has_error:
        failed.append(str(path.relative_to(root)))
        def errors(node):
            if node.type == 'ERROR' or node.is_missing:
                print(path.relative_to(root), node.start_point, node.type)
            for child in node.children:
                errors(child)
        errors(tree.root_node)
assert not failed, failed
print(f'PASS: Swift grammar parser accepted {len(files)} files. SDK types and macros NOT VERIFIED.')
