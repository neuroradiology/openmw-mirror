#include "quickfileparser.hpp"

#include "scanner.hpp"
#include "skipparser.hpp"

Compiler::QuickFileParser::QuickFileParser(ErrorHandler& errorHandler, const Context& context, Locals& locals)
    : Parser(errorHandler, context)
    , mDeclarationParser(errorHandler, context, locals)
    , mShouldAttemptToSkip(true)
{
}

bool Compiler::QuickFileParser::parseName(const std::string& name, const TokenLoc& loc, Scanner& scanner)
{
    if (mShouldAttemptToSkip)
        scanner.skipMismatchedQuotesTillReferenceOperator();
    SkipParser skip(getErrorHandler(), getContext());
    scanner.scan(skip);
    return true;
}

bool Compiler::QuickFileParser::parseKeyword(int keyword, const TokenLoc& loc, Scanner& scanner)
{
    if (keyword == Scanner::K_end)
        return false;

    if (keyword == Scanner::K_short || keyword == Scanner::K_long || keyword == Scanner::K_float)
    {
        mDeclarationParser.reset();
        scanner.putbackKeyword(keyword, loc);
        scanner.scan(mDeclarationParser);
        return true;
    }

    SkipParser skip(getErrorHandler(), getContext());
    scanner.scan(skip);
    return true;
}

bool Compiler::QuickFileParser::parseSpecial(int code, const TokenLoc& loc, Scanner& scanner)
{
    if (code != Scanner::S_newline)
    {
        if (code == Scanner::S_ref && mShouldAttemptToSkip)
            mShouldAttemptToSkip = false;
        SkipParser skip(getErrorHandler(), getContext());
        scanner.scan(skip);
    }
    else
        mShouldAttemptToSkip = true;

    return true;
}

void Compiler::QuickFileParser::parseEOF(Scanner& scanner) {}
