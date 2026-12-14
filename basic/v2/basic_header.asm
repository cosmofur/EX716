# List of Global Functions
# Required because 'I' files can't do second pass processing on content from 'I' files that are not yet loaded.
G BasicCommandTable
G KeyWordTable G CommandTable G TokenTable
G BasicHelpText G BasicHelpText2 G BasicHelpText3
G BasicMain    
G DeleteLine
G DirArgTableToEntry
G DirEntryPtr
G DirEntryToArgTable
G DirLocate
G DirNewArgTable
G DirWriteEntry
G DiskNewBuffer
G DiskReadSector
# DiskWriteBlock returns the byte count; callers must consume it or @POPNULL.
G DiskWriteBlock
G DiskWriteSector
G ExecuteCommand
G FindLine
G InitProgramStorage
G InsertLine
G InsertOrDeleteLine
G ListProgram
G MainLoop
G NextToken
G ParseLineNumber
G ParseLineOrCommand
G ProgramEnd
G ProgramStart
G ReplaceLine
G RmComments
G RunStub
G DiskBuf
G TokenizeCommand
G TryNextNum
