#include "terminalitem.hpp"

#include "reader.hpp"
//#include "esmwriter.hpp"

namespace ESM4
{

    void TerminalItem::load(ESM4::Reader& reader)
    {
        ENAMstruct s;
       reader.getString(s.itemText);//ESM4::SUB_ITXT,
       reader.getString(s.resultText);//ESM4::SUB_RNAM,
       reader.get(s.flags);//ESM4::SUB_ANAM,
       reader.getFormId(s.displayNote);//ESM4::SUB_INAM,
       reader.getFormId(s.subMenu);//ESM4::SUB_TNAM,
        mList.push_back(s);
    }


} // end namespace
