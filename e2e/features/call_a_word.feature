# @three-players = needs three players; turn order is Petros, Giannis, Kostas
# Points used here: COMP 10, COMPARE 13, COMPETE 13, COMPUTER 14, COMPLICATED 20.
# COMPARY and COMPARIST are not in the dictionary.

Feature: Call a word
  On their turn, a player can call the complete word they have in mind.
  Each opponent accepts it, challenges it, or continues the fragment
  with another word.

  Rule: A word can be called on your turn, once the fragment has 4 letters

    Scenario: Calling a word asks the opponent to respond
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And it is Petros's turn
      When Petros calls the word "COMPARE"
      Then Giannis sees that Petros called "COMPARE"
      And Giannis has 30 seconds to continue, challenge or accept

    Scenario: A player changes their mind before calling
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And it is Petros's turn
      And Petros has started to call a word
      When Petros cancels
      Then no word is called
      And it is still Petros's turn

    Scenario: A word cannot be called while the fragment is too short
      Given a game between Petros and Giannis
      And the fragment is "COM"
      When it is Petros's turn
      Then Petros cannot call a word

    Scenario: A word cannot be called out of turn
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      When it is Giannis's turn
      Then Petros cannot call a word

    Scenario Outline: The called word must extend the fragment
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And it is Petros's turn
      When Petros tries to call the word "<word>"
      Then the call is rejected because the word <reason>
      And Petros can enter another word

      Examples:
        | word   | reason                          |
        | PLANET | does not start with "COMP"      |
        | COMP   | is not longer than the fragment |

  Rule: Accepting lets the caller score if the word is valid

    Scenario: The opponent accepts a valid word
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis accepts
      Then Petros scores 13 points
      And Giannis starts the next round

    Scenario: The opponent accepts an invalid word
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARY"
      When Giannis accepts
      Then nobody scores
      And Petros starts the next round

    Scenario: Not responding in time counts as accepting
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis's 30 seconds run out
      Then Petros scores 13 points
      And Giannis starts the next round

  Rule: Challenging pays off only if the called word is invalid

    Scenario: The opponent challenges an invalid word
      Given a game between Petros and Giannis
      And the fragment is "COMP" with a pot of 10
      And Petros has called the word "COMPARY"
      When Giannis challenges the call
      Then Giannis scores the bluff bonus of 3 points
      And Petros starts the next round

    Scenario: The opponent challenges a valid word
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis challenges the call
      Then Petros scores 13 points
      And Giannis starts the next round

  Rule: Continuing the fragment beats the caller if the word is worth more points

    Scenario: The opponent continues with a word worth more points
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis continues with "COMPUTER"
      Then Giannis scores 14 points
      And Petros starts the next round

    Scenario Outline: The caller wins if the continuation is not worth more points
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "<called>"
      When Giannis continues with "<word>"
      Then Petros scores <points> points
      And Giannis starts the next round

      Examples:
        | called   | word    | points |
        | COMPARE  | COMPETE | 13     |
        | COMPUTER | COMPARE | 14     |

    Scenario: Any valid continuation beats an invalid called word
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARY"
      When Giannis continues with "COMPARE"
      Then Giannis scores 13 points
      And Petros starts the next round

    Scenario: The opponent continues with an invalid word
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis continues with "COMPARIST"
      Then Petros scores 13 points
      And Giannis starts the next round

    Scenario: Both words are invalid
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARY"
      When Giannis continues with "COMPARIST"
      Then nobody scores
      And Giannis starts the next round

    Scenario Outline: The continuation must be another word that extends the fragment
      Given a game between Petros and Giannis
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis tries to continue with "<word>"
      Then the continuation is rejected because it <reason>
      And Giannis can respond again in the time that is left

      Examples:
        | word    | reason                          |
        | COMPARE | repeats the called word         |
        | COMP    | is not longer than the fragment |
        | PLANET  | does not start with "COMP"      |

  @three-players
  Rule: With three players, each opponent responds separately

    Scenario: The call is settled once everyone has responded
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis accepts
      Then the call is still waiting for Kostas
      And nobody has scored yet

    # Each opponent is worth half of COMPARE's 13 points, rounded down to 6.
    Scenario: The caller earns a share from each opponent who does not beat the call
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis accepts
      And Kostas challenges the call
      Then the points scored are:
        | Petros  | 12 |
        | Giannis | 0  |
        | Kostas  | 0  |

    Scenario: Only the best continuation scores
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis continues with "COMPUTER"
      And Kostas continues with "COMPLICATED"
      Then the points scored are:
        | Petros  | 6  |
        | Giannis | 0  |
        | Kostas  | 20 |
      And Giannis starts the next round

    Scenario: No continuation scores if none is worth more than the called word
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP"
      And Petros has called the word "COMPUTER"
      When Giannis accepts
      And Kostas continues with "COMPARE"
      Then the points scored are:
        | Petros  | 14 |
        | Giannis | 0  |
        | Kostas  | 0  |

    Scenario: Every player who challenges an invalid word scores
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP" with a pot of 10
      And Petros has called the word "COMPARY"
      When Giannis challenges the call
      And Kostas challenges the call
      Then the points scored are:
        | Petros  | 0 |
        | Giannis | 3 |
        | Kostas  | 3 |
      And Petros starts the next round

    Scenario: A missing response counts as accepting
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      And Giannis has challenged the call
      When Kostas's 30 seconds run out
      Then the points scored are:
        | Petros  | 12 |
        | Giannis | 0  |
        | Kostas  | 0  |

  Rule: A call can win the game

    Scenario: The caller reaches 50 points
      Given a game between Petros and Giannis
      And Petros has 40 points
      And the fragment is "COMP"
      And Petros has called the word "COMPARE"
      When Giannis accepts
      Then the game ends
      And Petros wins with 53 points
