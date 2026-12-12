-- ============================================================
-- ANTI_REBOND : resynchronisation + anti-rebond d'un bouton
-- ou d'un interrupteur, avec impulsion sur front montant.
--   sortie  : niveau stable (change apres N_STABLE clk stables)
--   appui   : impulsion 1 clk quand sortie passe a '1'
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity ANTI_REBOND is
    generic (
        N_STABLE : positive := 250_000      -- 10 ms a 25 MHz
    );
    port (
        clk    : in  STD_LOGIC;
        entree : in  STD_LOGIC;
        sortie : out STD_LOGIC;
        appui  : out STD_LOGIC
    );
end entity ANTI_REBOND;

architecture RTL of ANTI_REBOND is
    signal sync    : STD_LOGIC_VECTOR(1 downto 0) := (others => '0');
    signal cnt     : natural range 0 to N_STABLE := 0;
    signal etat    : STD_LOGIC := '0';
    signal appui_r : STD_LOGIC := '0';
begin

    process (clk)
    begin
        if rising_edge(clk) then
            sync    <= sync(0) & entree;
            appui_r <= '0';
            if sync(1) = etat then
                cnt <= 0;
            elsif cnt = N_STABLE - 1 then
                cnt  <= 0;
                etat <= sync(1);
                if sync(1) = '1' then
                    appui_r <= '1';
                end if;
            else
                cnt <= cnt + 1;
            end if;
        end if;
    end process;

    sortie <= etat;
    appui  <= appui_r;

end architecture RTL;
