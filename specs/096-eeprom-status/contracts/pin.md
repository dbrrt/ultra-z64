# Contract: EEPROM status

A joybus block whose first byte is FF, then 01 03 00, and that ends with FE, answers 80 00 00 in the three response bytes. A block read of address 0 with no attached save returns eight FF bytes and does not set the error bit.

A controller read and an attached EEPROM read still match.
