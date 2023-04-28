import sys
import re
import os
gname=str(sys.argv[1])
com='<crs:Group>'

def editgroup(filename):

    with open(filename, 'r') as f:
        lines = f.readlines()
        for index, line in enumerate(lines):
            if com in line:
                repline=lines[index+2]
                print(repline)
                newline = '<rdf:li xml:lang="x-default">'+gname+'</rdf:li>'
                print(newline)
import os

root_dir = '.'

for directory, subdirectories, files in os.walk(root_dir):
    for file in files:
        print (os.path.join(directory, file))
        editgroup(file)