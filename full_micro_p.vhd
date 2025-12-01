----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 10/02/2025 03:36:50 PM
-- Design Name: 
-- Module Name: full_micro_p - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity full_micro_p is
    Port (  CLK : in STD_LOGIC;
            CLK_fast : in STD_LOGIC;
            RST_n : in STD_LOGIC;
            INST : out STD_LOGIC_VECTOR (7 downto 0);
            QA : out STD_LOGIC_VECTOR (7 downto 0);
             --QB : out STD_LOGIC_VECTOR (7 downto 0)
            seg : out STD_LOGIC_VECTOR (6 downto 0);
            an : out STD_LOGIC_VECTOR (3 downto 0)
            );
end full_micro_p;

architecture Behavioral of full_micro_p is


  signal IP: std_logic_vector(7 downto 0);
  
  signal LC: std_logic;
  signal LC2: std_logic_vector (2 downto 0);
  signal LC3: std_logic;
  signal QA_mem : std_logic_vector (7 downto 0);
  signal QB_mem : std_logic_vector (7 downto 0);
  signal S_mem : std_logic_vector (7 downto 0);
  signal OUTP_mem : std_logic_vector (7 downto 0);
    
  signal MUX : std_logic_vector (7 downto 0);

  
  signal LI_DI: std_logic_vector(31 downto 0) := (others => '0');
  signal LI_DI_op_temp: std_logic_vector(7 downto 0) := (others => '0');
  signal DI_EX: std_logic_vector(31 downto 0) := (others => '0');
  signal EX_Mem: std_logic_vector(23 downto 0) := (others => '0');
  signal Mem_RE: std_logic_vector(23 downto 0) := (others => '0');
  
  signal address: std_logic_vector(3 downto 0) := (others => '0');

  -- Hazard detection signals
  signal hazard   : std_logic := '0';
  signal stall    : std_logic := '0';
  signal op_EX    : std_logic_vector(7 downto 0) := (others => '0');  -- opcode in DI_EX
  signal op_ID    : std_logic_vector(7 downto 0) := (others => '0');  -- opcode from IF/ID (LI_DI_op_temp)
  signal dest_EX  : std_logic_vector(3 downto 0) := (others => '0');  -- destination reg in DI_EX
  signal srcA_ID  : std_logic_vector(3 downto 0) := (others => '0');  -- A addr in LI_DI
  signal srcB_ID  : std_logic_vector(3 downto 0) := (others => '0');  -- B addr in LI_DI
  
  signal LED_out: std_logic_vector(6 downto 0) := "1111000";
  signal Anode_Activate: std_logic_vector(3 downto 0) := "0100";-- logique inverse
  
    
  
  
--OUTP OP: 31 downto 24, C: 23 downto 16, B: 15 downto 8, A: 7 downto 0
--OUTP C: 31 downto 24, B: 23 downto 16, OP: 15 downto 8, A: 7 downto 0

 
begin
    

    --Etage 1-2 :memoire instruction
    
    uut: entity work.InstructionMemory(Behavioral)
        port map (
                CLK => CLK, ADDR => IP, RST=>RST_n,
                OUTP(23 downto 16)   => LI_DI(7 downto 0),        --A
                OUTP(31 downto 24)  => LI_DI_op_temp,   --LI_DI(15 downto 8),      --OP
                OUTP(15 downto 8)   => LI_DI(23 downto 16),     --B
                OUTP(7 downto 0)  => LI_DI(31 downto 24)      --C
                
                );
    
    --Etage 2-3: Banc de registre
    dut: entity work.regfile16x8(rtl)
        port map (
              CLK    => CLK,
              RST_n => RST_n,
              A_addr => std_logic_vector(LI_DI(19 downto 16)),
              B_addr => std_logic_vector(LI_DI(27 downto 24)),
              W_addr => std_logic_vector(Mem_RE(3 downto 0)),
              WE     => LC,
              DATA   => std_logic_vector(Mem_RE(23 downto 16)),
              QA     => QA_mem,
              QB     => QB_mem
    );
    
    --Etage 3-4: UAL
    
    alu: entity work.ALU(Behavioral)
    port map (
      A => DI_EX(23 downto 16),--DI_EX B
      B => DI_EX(31 downto 24) ,--DI_EX C
      Ctrl_Alu => LC2,
      S => S_mem
    );
    
    --etage 4-5: Memoire de donnees
    
    dm: entity work.DataMemory(Behavioral)
        port map (
        CLK => CLK,
        RST => RST_n,
        RW => LC3,
        ADDR => MUX,
        INP => EX_Mem(23 downto 16),
        OUTP => OUTP_mem
        );
 
  -- Hazard signals wiring (concurrent assignments)
  -- op_EX = opcode currently in DI_EX (instruction in EX stage)
  op_EX   <= DI_EX(15 downto 8);
  -- op_ID = opcode fetched (IF/ID stage), before being possibly converted to NOP by stall
  op_ID   <= LI_DI_op_temp;
  -- dest_EX: destination register index of instruction in EX stage
  -- (DI_EX lower nibble assumed to be destination reg; consistent with pipeline assignments)
  dest_EX <= DI_EX(3 downto 0);
  -- src addresses from IF/ID (LI_DI) used to read regfile in stage 2
  srcA_ID <= LI_DI(19 downto 16);
  srcB_ID <= LI_DI(27 downto 24);

  -- RAW hazard detection (conservative, matches BE opcodes)
  -- Producer opcodes (those that write a register): 0x01,0x02,0x03,0x14,0x15,0x16,0x17,0x05,0x06,0x07
  -- Consumer that read both A and B: 0x01,0x02,0x03,0x14,0x15,0x16
  -- Consumer that read only A: 0x17 (NOT), 0x05 (COP)
  -- Consumer STORE (0x08) reads B (source register)
  hazard <= '1' when
    (
      (op_EX = x"01" or op_EX = x"02" or op_EX = x"03" or op_EX = x"14" or op_EX = x"15" or op_EX = x"16" or op_EX = x"17" or op_EX = x"05" or op_EX = x"06" or op_EX = x"07")
      and
      (
        ( (op_ID = x"01" or op_ID = x"02" or op_ID = x"03" or op_ID = x"14" or op_ID = x"15" or op_ID = x"16")
          and (dest_EX = srcA_ID or dest_EX = srcB_ID)
        )
        or
        ( (op_ID = x"17" or op_ID = x"05") and (dest_EX = srcA_ID) )
        or
        ( (op_ID = x"08") and (dest_EX = srcB_ID) )
      )
    )
  else '0';

  stall <= hazard; -- stall the fetch when hazard detected

  --incrementation IP (now controlled by stall)
    process(CLK) is
    begin
    if rising_edge(CLK) then
        if RST_n = '0' then
            IP <= (others => '0');
        else
            if stall = '0' then
                IP <= IP + 1;
            else
                -- when stalled, IP does not increment (inserting NOP into pipeline)
                IP <= IP;
            end if;
        end if;
    end if;
    end process;
    
    process(CLK) is
    begin
    if rising_edge(CLK) then
        Mem_RE(15 downto 0)<= EX_Mem(15 downto 0);
        
        

        --MUX
        if  (EX_Mem(15 downto 8) = x"07") then
            Mem_RE(23 downto 16) <= OUTP_mem;--
        else 
            Mem_RE(23 downto 16) <= EX_Mem(23 downto 16);
        end if;
        
        EX_Mem(15 downto 0) <= DI_EX(15 downto 0);
        --MUX
        if  ((DI_EX(15 downto 8) = x"06") or (DI_EX(15 downto 8) = x"05") or (DI_EX(15 downto 8) = x"07")) then
            EX_Mem(23 downto 16) <= DI_EX(23 downto 16);
        else 
            EX_Mem(23 downto 16) <= S_mem;
        end if;
        
        DI_EX(15 downto 0) <= LI_DI(15 downto 0);
        DI_EX(31 downto 24) <= QB_mem;--Qb -->DI_EX C
        
        --MUX
        if  ((LI_DI(15 downto 8) = x"06") or (LI_DI(15 downto 8) = x"07")) then
            DI_EX(23 downto 16) <= LI_DI(23 downto 16);
        else 
            DI_EX(23 downto 16) <= QA_mem;
        end if;
        
        
    end if;
    end process;
    
    --7-segment
    process(CLK_fast) is
    begin
        if rising_edge(CLK_fast) then
        LED_out <= "1111111";
        
        case Anode_Activate is
            when "0111" => Anode_Activate <= "1011";
            when "1011" => Anode_Activate <= "1101";
            when "1101" => Anode_Activate <= "1110";
            when "1110" => Anode_Activate <= "0111";
            
            when "0000" => Anode_Activate <= "0111";
            when "0001" => Anode_Activate <= "0111";
            when "0010" => Anode_Activate <= "0111";
            when "0011" => Anode_Activate <= "0111";
            when "0100" => Anode_Activate <= "0111";
            when "0101" => Anode_Activate <= "0111";
            when "0110" => Anode_Activate <= "0111";
            when "1000" => Anode_Activate <= "0111";
            when "1001" => Anode_Activate <= "0111";
            when "1010" => Anode_Activate <= "0111";
            when "1100" => Anode_Activate <= "0111";
            when "1111" => Anode_Activate <= "0111";
         end case;
        
        case Anode_Activate is
            when "0111" =>
                case LI_DI_op_temp(3 downto 0) is
                    when "0000" => LED_out <= "0000001";
                    when "0001" => LED_out <= "1001111";
                    when "0010" => LED_out <= "0010010";
                    when "0011" => LED_out <= "0000110";
                    when "0100" => LED_out <= "1001100";
                    when "0101" => LED_out <= "0100100";
                    when "0110" => LED_out <= "0100000";
                    when "0111" => LED_out <= "0001111";
                    when "1000" => LED_out <= "0000000";
                    when "1001" => LED_out <= "0000100";
                    when "1010" => LED_out <= "0001000";--A
                    when "1011" => LED_out <= "1100000";--b
                    when "1100" => LED_out <= "1110010";--c
                    when "1101" => LED_out <= "1000010";--d
                    when "1110" => LED_out <= "0110000";--E
                    when "1111" => LED_out <= "0011000";--F
                end case;
                
            when "1011" =>
                case LI_DI(3 downto 0) is
                        when "0000" => LED_out <= "0000001";
                        when "0001" => LED_out <= "1001111";
                        when "0010" => LED_out <= "0010010";
                        when "0011" => LED_out <= "0000110";
                        when "0100" => LED_out <= "1001100";
                        when "0101" => LED_out <= "0100100";
                        when "0110" => LED_out <= "0100000";
                        when "0111" => LED_out <= "0001111";
                        when "1000" => LED_out <= "0000000";
                        when "1001" => LED_out <= "0000100";
                        when "1010" => LED_out <= "0001000";--A
                        when "1011" => LED_out <= "1100000";--b
                        when "1100" => LED_out <= "1110010";--c
                        when "1101" => LED_out <= "1000010";--d
                        when "1110" => LED_out <= "0110000";--E
                        when "1111" => LED_out <= "0011000";--F
                 end case;
             when "1101" =>
                  case LI_DI(19 downto 16) is
                        when "0000" => LED_out <= "0000001";
                        when "0001" => LED_out <= "1001111";
                        when "0010" => LED_out <= "0010010";
                        when "0011" => LED_out <= "0000110";
                        when "0100" => LED_out <= "1001100";
                        when "0101" => LED_out <= "0100100";
                        when "0110" => LED_out <= "0100000";
                        when "0111" => LED_out <= "0001111";
                        when "1000" => LED_out <= "0000000";
                        when "1001" => LED_out <= "0000100";
                        when "1010" => LED_out <= "0001000";--A
                        when "1011" => LED_out <= "1100000";--b
                        when "1100" => LED_out <= "1110010";--c
                        when "1101" => LED_out <= "1000010";--d
                        when "1110" => LED_out <= "0110000";--E
                        when "1111" => LED_out <= "0011000";--F
                   end case;
                   
                   
             when "1110" =>
                  case LI_DI(27 downto 24) is
                        when "0000" => LED_out <= "0000001";
                        when "0001" => LED_out <= "1001111";
                        when "0010" => LED_out <= "0010010";
                        when "0011" => LED_out <= "0000110";
                        when "0100" => LED_out <= "1001100";
                        when "0101" => LED_out <= "0100100";
                        when "0110" => LED_out <= "0100000";
                        when "0111" => LED_out <= "0001111";
                        when "1000" => LED_out <= "0000000";
                        when "1001" => LED_out <= "0000100";
                        when "1010" => LED_out <= "0001000";--A
                        when "1011" => LED_out <= "1100000";--b
                        when "1100" => LED_out <= "1110010";--c
                        when "1101" => LED_out <= "1000010";--d
                        when "1110" => LED_out <= "0110000";--E
                        when "1111" => LED_out <= "0011000";--F
                   end case;
                   
            when "0000" => Anode_Activate <= "0111";
            when "0001" => Anode_Activate <= "0111";
            when "0010" => Anode_Activate <= "0111";
            when "0011" => Anode_Activate <= "0111";
            when "0100" => Anode_Activate <= "0111";
            when "0101" => Anode_Activate <= "0111";
            when "0110" => Anode_Activate <= "0111";
            when "1000" => Anode_Activate <= "0111";
            when "1001" => Anode_Activate <= "0111";
            when "1010" => Anode_Activate <= "0111";
            when "1100" => Anode_Activate <= "0111";
            when "1111" => Anode_Activate <= "0111";
        end case;
        end if;
    end process;
        
    
    LC <= '0' when (Mem_RE(15 downto 8) = x"00") else '1';
    LC2 <= "000" when (
                        (DI_EX(15 downto 8) = x"08") or 
                        (DI_EX(15 downto 8) = x"07") or 
                        (DI_EX(15 downto 8) = x"06") or
                        (DI_EX(15 downto 8) = x"05")  
                        ) 
                        else DI_EX(10 downto 8);
    LC3 <= '0' when (EX_Mem(15 downto 8) = x"08") else '1';
    
    MUX <= EX_Mem(23 downto 16) when (EX_Mem(15 downto 8) = x"07") else EX_Mem(7 downto 0);

    -- Insert NOP when stall = '1' by forcing opcode field in LI_DI to 0x00
    LI_DI(15 downto 8) <= LI_DI_op_temp when (stall = '0') else x"00";
    INST<= LI_DI_op_temp;
        
    QA<=QA_mem;--sortie µp
  --  QB<=QB_mem;--sortie µp
    an <=Anode_Activate;
    seg <=LED_out;
end Behavioral;
