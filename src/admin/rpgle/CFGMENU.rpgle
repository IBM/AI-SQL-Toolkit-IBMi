**FREE
//==============================================================================
// AI-SQL-Toolkit-IBMi Configuration Administration - Main Menu Program
//==============================================================================
// Purpose: Main menu controller for AI-SQL-Toolkit-IBMi configuration administration
//          Routes user to appropriate configuration programs
//
// Compilation:
//   CRTSQLRPGI OBJ(AISQLTKT/CFGMENU) +
//              SRCSTMF('/path/to/AI-SQL-Toolkit-IBMi/src/admin/rpgle/CFGMENU.rpgle') +
//              COMMIT(*NONE) +
//              DBGVIEW(*SOURCE) +
//              COMPILEOPT('DFTACTGRP(*NO) ACTGRP(*NEW) TGTCCSID(*JOB)') +
//              USRPRF(*OWNER)
//
// Author: AI-SDK-Db2-IBMi Project
// Date: 2026-03-22
//==============================================================================

Ctl-Opt DftActGrp(*No) ActGrp(*New) Option(*SrcStmt:*NoDebugIO);

// Display file
Dcl-F CFGMENUD WorkStn IndDs(Indicators);

// Indicator data structure
Dcl-Ds Indicators;
  Exit Ind Pos(3);
End-Ds;

// Screen fields

// Program variables
Dcl-S ValidOption Ind;

//==============================================================================
// External Program Prototypes
//==============================================================================

// User Management
Dcl-PR CFGUSER ExtPgm('CFGUSER');
End-PR;

// WatsonX Configuration
Dcl-PR CFGWX ExtPgm('CFGWX');
End-PR;

// Ollama Configuration
Dcl-PR CFGOLLAMA ExtPgm('CFGOLLAMA');
End-PR;

// OpenAI Compatible Configuration
Dcl-PR CFGOPENAI ExtPgm('CFGOPENAI');
End-PR;

// Kafka Configuration
Dcl-PR CFGKAFKA ExtPgm('CFGKAFKA');
End-PR;

// Slack Configuration
Dcl-PR CFGSLACK ExtPgm('CFGSLACK');
End-PR;

// Twilio Configuration
Dcl-PR CFGTWILIO ExtPgm('CFGTWILIO');
End-PR;

//==============================================================================
// Main Processing
//==============================================================================

Dow Not Exit;
  // Clear error message
  ErrMsg = *Blanks;
  
  // Display menu
  Exfmt MENU;
  
  // Check for exit
  If Exit;
    Leave;
  EndIf;
  
  // Validate and process option
  ValidOption = *On;
  
  Select;
    // User Management
    When Option = '1';
      CallP CFGUSER();
      
    // WatsonX Configuration
    When Option = '2';
      CallP CFGWX();
      
    // Ollama Configuration
    When Option = '3';
      CallP CFGOLLAMA();
      
    // OpenAI Compatible Configuration
    When Option = '4';
      CallP CFGOPENAI();
      
    // Kafka Configuration
    When Option = '5';
      CallP CFGKAFKA();
      
    // Slack Configuration
    When Option = '6';
      CallP CFGSLACK();
      
    // Twilio Configuration
    When Option = '7';
      CallP CFGTWILIO();
      
    // Exit
    When Option = '90';
      Leave;
      
    // Invalid option
    Other;
      ValidOption = *Off;
      ErrMsg = 'Invalid option. Please select 1-7 or 90.';
  EndSl;
  
  // Clear option field after processing
  If ValidOption;
    Option = *Blanks;
  EndIf;
EndDo;

*InLR = *On;
Return;