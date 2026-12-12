CXXFLAGS = -std=c++17 -Wall -g

odinc: parser.tab.o lex.yy.o ast.o
	g++ -o $@ $^

parser.tab.c parser.tab.h: parser.y ast.h
	bison -d parser.y

lex.yy.c: lexer.l parser.tab.h
	flex -o lex.yy.c lexer.l

# bison/flex выдают .c, но код - C++, поэтому компилируем с -x c++
parser.tab.o: parser.tab.c ast.h
	g++ $(CXXFLAGS) -x c++ -c parser.tab.c -o $@

lex.yy.o: lex.yy.c parser.tab.h
	g++ $(CXXFLAGS) -x c++ -c lex.yy.c -o $@

ast.o: ast.cpp ast.h
	g++ $(CXXFLAGS) -c ast.cpp -o $@

clean:
	rm -f odinc *.o parser.tab.c parser.tab.h lex.yy.c
