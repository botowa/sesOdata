class Z_CL_MM_SES_GAS_DPC_EXT definition
  public
  inheriting from Z_CL_MM_SES_GAS_DPC
  create public .

public section.

  methods /IWBEP/IF_MGW_APPL_SRV_RUNTIME~CREATE_DEEP_ENTITY
    redefinition .
protected section.

  methods ADAPT_PO_POSITION
    redefinition .
  methods AVAILABLESERVICE_GET_ENTITYSET
    redefinition .
  methods GET_EKGRP
    redefinition .
  methods GET_EKORG
    redefinition .
  methods PURCHASEORDEROVE_GET_ENTITYSET
    redefinition .
  methods PURCHASEORDERPOS_GET_ENTITYSET
    redefinition .
  methods PURCHASEORDERSET_GET_ENTITY
    redefinition .
  methods BOMMATERIALSET_GET_ENTITYSET
    redefinition .
private section.

  methods GET_FLAG_AUTOMAT_RELEASE
    returning
      value(RV_CVALUE) type ZMM_SES_TVALUE .
  methods POST_GOOD_RECEIPT
    importing
      !IM_DEEP_ENTITY type ZMM_SES_DEEP_ENTITY_S
      !IM_POITEM type BAPIMEPOITEM_TP
    raising
      /IWBEP/CX_MGW_BUSI_EXCEPTION .
ENDCLASS.



CLASS Z_CL_MM_SES_GAS_DPC_EXT IMPLEMENTATION.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Public Method Z_CL_MM_SES_GAS_DPC_EXT->/IWBEP/IF_MGW_APPL_SRV_RUNTIME~CREATE_DEEP_ENTITY
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING(optional)
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING(optional)
* | [--->] IV_SOURCE_NAME                 TYPE        STRING(optional)
* | [--->] IO_DATA_PROVIDER               TYPE REF TO /IWBEP/IF_MGW_ENTRY_PROVIDER
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR(optional)
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH(optional)
* | [--->] IO_EXPAND                      TYPE REF TO /IWBEP/IF_MGW_ODATA_EXPAND
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY_C(optional)
* | [<---] ER_DEEP_ENTITY                 TYPE REF TO DATA
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD /iwbep/if_mgw_appl_srv_runtime~create_deep_entity.
    "Create one or multiple SES based on the given data
    "Note that the data is provided as a deep entity, which means that we get the data for the SES head as well as the entered services
    "and the attachments uplaoded by the vendor

    "PoNumbersMassPosting property of the deep entity is always initial here
    "However, note the following: the deep entity for the SES is only connected to a PO, not to an item within that PO
    "The services contained are associated with an item position within the PO
    "Since SAP expects that a SES referes to one PO and one item position within that PO, group the services by PO item position and
    "create one SES for each group
    "As a conclusion, you may need to create multiple SES in case the services contained refer to different PO item positions

    "Independent of the posting type, we need to do the following steps for each SES:
    "- Create the SES itself using BAPI_ENTRYSHEET_CREATE
    "- Store the attachments passed along with the SES
    "- Release the service entry sheet according to the logic described in the concept
    "  Use BAPI_ENTRYSHEET_GETRELINFO and BAPI_ENTRYSHEET_RELEASE therefore
    "- Post goods receipt using BAPI_GOODSMVT_CREATE

    DATA: ls_deep_entity    TYPE zmm_ses_deep_entity_s,
          rt_return         TYPE TABLE OF  bapiret2,
          rt_poitem         TYPE TABLE OF  bapimepoitem,
          rt_poaddrdelivery TYPE TABLE OF bapimepoaddrdelivery,
          rt_poschedule     TYPE TABLE OF  bapimeposchedule,
          rt_services       TYPE TABLE OF bapiesllc,
          rt_poaccount      TYPE  bapimepoaccount_tp,
          is_poheader       TYPE bapimepoheader,
          rt_pocomponents   TYPE  TABLE OF bapimepocomponent,
          lv_sheet_number   TYPE lblni,
          lx_message_container TYPE REF TO /iwbep/if_message_container.

    io_data_provider->read_entry_data(
      IMPORTING
        es_data = ls_deep_entity
    ).


    CALL FUNCTION 'BAPI_PO_GETDETAIL1'
      EXPORTING
        purchaseorder      = ls_deep_entity-po_number
        account_assignment = 'X'
        services           = 'X'
      IMPORTING
        poheader           = is_poheader
      TABLES
        return             = rt_return
        poitem             = rt_poitem
        poaccount          = rt_poaccount
        poaddrdelivery     = rt_poaddrdelivery
        poschedule         = rt_poschedule
        poservices         = rt_services
        pocomponents       = rt_pocomponents.

    DATA(ls_deep_entity_copy) = ls_deep_entity.

    "Getting positions of services
    LOOP AT ls_deep_entity_copy-toservices ASSIGNING FIELD-SYMBOL(<fs_service>).
      READ TABLE rt_poitem
              TRANSPORTING NO FIELDS WITH KEY
              po_item = <fs_service>-po_position.
      DATA(lv_tabix) = sy-tabix.
      TRY .
          <fs_service>-po_position = rt_poitem[ lv_tabix + 1 ]-po_item.
        CATCH  cx_sy_itab_line_not_found.
      ENDTRY.


    ENDLOOP.

    TRY .
        lv_sheet_number = me->create_ses( EXPORTING im_deep_entity = ls_deep_entity_copy
                                     im_poitem  = rt_poitem
                                     im_services = rt_services
                                     im_account = rt_poaccount
                                     im_auto_release = CONV abap_bool( get_flag_automat_release( ) )  ).




        me->store_attachment(
          EXPORTING
            iv_deep_entity = ls_deep_entity_copy
        ).

        me->post_good_receipt( EXPORTING im_deep_entity = ls_deep_entity
                                         im_poitem = rt_poitem
                                         ).





      CATCH /iwbep/cx_mgw_busi_exception.

        lx_message_container = me->mo_context->get_message_container( ).
        lx_message_container->add_message_text_only(
         EXPORTING
           iv_msg_type = 'E'
           iv_msg_text = 'Beim Schreiben des Service Entry Sheets ist ein Fehler aufgetreten.'
        ).

        RAISE EXCEPTION TYPE /iwbep/cx_mgw_busi_exception
          EXPORTING
            message_container = lx_message_container.

    ENDTRY.

    copy_data_to_ref(
      EXPORTING
        is_data = ls_deep_entity
      CHANGING
        cr_data = er_deep_entity
    ).

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_GAS_DPC_EXT->ADAPT_PO_POSITION
* +-------------------------------------------------------------------------------------------------+
* | [--->] IT_ITEMS                       TYPE        T_PO_ITEMS
* | [--->] IV_ITEMNR                      TYPE        EBELP
* | [<-()] RV_ITEM_NR                     TYPE        I
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD adapt_po_position.
    DATA: lv_last_item TYPE bapiekpo.

    " Init last item
    READ TABLE it_items INTO lv_last_item INDEX 1.

    LOOP AT it_items INTO DATA(lv_item).
      IF lv_item-po_item EQ iv_itemnr.
        rv_item_nr = lv_last_item-po_item.
        EXIT.
      ENDIF.
      lv_last_item = lv_item.
    ENDLOOP.

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_GAS_DPC_EXT->AVAILABLESERVICE_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_AVAILABLESERVICES
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD availableservice_get_entityset.
    "Get the list of available services
    "Depending on the filters provided, different logics need to be implemented
    "- Only PO number filter (operator equals): Return base services for the given PO (request 9)
    "- Vendor number and PO number filters (operator equals): Return additional services that can be added by the user (request 11 and 11.1)
    "  Note that service number and service text filters may optionally be passed as well (operation contains, then we want to search for
    "  services that match these search criteria)

    "Base service = Services that are defined for the PO item as services
    "Additional services = Remaining services defined for the vendor in its service catalog that are no base services for the given PO
    "(transactions ML33 to ML35)

    "For each service that matches the filter settings, return the following information:
    "- PO number and item position within the PO (only in case the service is a base service for a PO, request 9)
    "- Service number and Service short text
    "- Vendor number this service is allowed for
    "- Default amount (only important for base services, otherwise 0): The currently open amount for this service in the purchase order
    "- Unit: The default unit for this service, either from the PO or from the service catalog
    "- The (external) vendor service number from the service catalog


    DATA: lr_servicenr          TYPE RANGE OF char20,
*            ev_purchaseorder  TYPE  bapimepoheader-po_number,
          lr_servicetext        TYPE RANGE OF char45,
          lr_ponumber           TYPE RANGE OF char20,
          lr_vendornumber       TYPE RANGE OF char20,
          lr_replacement        TYPE RANGE OF char20,
          ev_purchaseorder      TYPE  bapimepoheader-po_number,
          rt_return             TYPE TABLE OF  bapiret2,
          rt_poitem             TYPE TABLE OF  bapimepoitem,
          rt_poaddrdelivery     TYPE TABLE OF bapimepoaddrdelivery,
          rt_poschedule         TYPE TABLE OF  bapimeposchedule,
          rt_services           TYPE TABLE OF bapiesllc,
          is_poheader           TYPE bapimepoheader,
          lv_rep_service        TYPE  bapisrvpar-service,
          is_servicegeneraldata TYPE  bapisrv,
          lr_base_service       TYPE RANGE OF asnum,
          lr_plant              TYPE RANGE OF werks_d.
*          rt_return             TYPE  TABLE OF bapiret2.
    .
    DATA: ls_entityset LIKE LINE OF et_entityset.

    DATA ls_filter LIKE LINE OF it_filter_select_options.

    "Get all specified filters
    TRY .
        ls_filter = it_filter_select_options[ property = 'ServiceNumber' ].
        lr_servicenr = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR ls_filter.

    TRY .
        ls_filter = it_filter_select_options[ property = 'ServiceText' ].
        lr_servicetext = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR ls_filter.

    TRY .
        ls_filter = it_filter_select_options[ property = 'PoNumber' ].
*        lr_ponumber = VALUE #( FOR ls_options IN  ls_filter-select_options
*                            ( sign = ls_options-sign
*                              option = 'EQ'
*                              low = |*{ ls_options-low }*| )
*                              ).
        ev_purchaseorder = ls_filter-select_options[ 1 ]-low .
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'VendorNumber' ].
        lr_vendornumber = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'ReplacementForService' ].
*        lr_replacement = VALUE #( FOR ls_options IN  ls_filter-select_options
*                            ( sign = ls_options-sign
*                              option = 'EQ'
*                              low = |*{ ls_options-low }*| )
*                              ).
        lv_rep_service =   ev_purchaseorder = ls_filter-select_options[ 1 ]-low .
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.


    CHECK ev_purchaseorder IS NOT INITIAL .

    CALL FUNCTION 'BAPI_PO_GETDETAIL1'
      EXPORTING
        purchaseorder  = ev_purchaseorder
        services       = 'X'
      IMPORTING
        poheader       = is_poheader
      TABLES
        return         = rt_return
        poitem         = rt_poitem
        poaddrdelivery = rt_poaddrdelivery
        poschedule     = rt_poschedule
        poservices     = rt_services.

    "When we have only PoNumber on filter
    " SES page: Get initially visible services (base service)
    IF lr_vendornumber IS  INITIAL.

      LOOP AT rt_poitem INTO DATA(ls_poitem) WHERE item_cat = '9' .
        TRY .
            ls_entityset-po_position = rt_poitem[ sy-tabix - 1 ]-po_item.
          CATCH  cx_sy_itab_line_not_found.
        ENDTRY.
        ls_entityset-po_number = ev_purchaseorder.
*        ls_entityset-po_position = ls_poitem-po_item.
        ls_entityset-vendor_number = is_poheader-vendor.
        TRY .
            DATA(ls_service) = rt_services[ pckg_no = ls_poitem-pckg_no  ].
            LOOP AT rt_services  INTO DATA(ls_service1) WHERE pckg_no = ls_service-subpckg_no.
              ls_entityset-service_number = ls_service1-service.
              ls_entityset-service_text = ls_service1-short_text.
              ls_entityset-amount = ls_service1-quantity.
              ls_entityset-unit = ls_service1-base_uom.
              APPEND ls_entityset TO et_entityset.
            ENDLOOP.
          CATCH  cx_sy_itab_line_not_found.
        ENDTRY.



      ENDLOOP.

      "SES page: Get additional services that can be added by the user
    ELSE.
      lr_base_service = VALUE #( FOR ls_services IN rt_services
                                WHERE ( service IS NOT INITIAL )
                                  ( sign = 'E' "Exclude
                                    option = 'EQ'
                                    low = ls_services-service )
                                    ).
      lr_plant = VALUE #( FOR ls_poitems IN rt_poitem
                                  ( sign = 'I'
                                    option = 'EQ'
                                    low = ls_poitems-plant )
                                    ).

      SELECT a~srvpos, b~asktx FROM a097 AS a
        INNER JOIN  asmdt AS b
        ON a~srvpos = b~asnum
        INTO TABLE @DATA(lt_additional_services)
        WHERE a~ekorg = @is_poheader-purch_org
                AND a~lifnr = @is_poheader-vendor
                AND a~werks IN @lr_plant
                AND a~srvpos IN @lr_base_service
                AND ( b~asktx IN @lr_servicetext OR
                      a~srvpos IN @lr_servicenr )
                AND b~spras = @sy-langu.

      IF sy-subrc NE 0.
        "Tobias Schießl, Fallback to use German language in case texts in sy-langu are not maintained
        SELECT a~srvpos, b~asktx FROM a097 AS a
          INNER JOIN  asmdt AS b
          ON a~srvpos = b~asnum
          INTO TABLE @lt_additional_services
          WHERE a~ekorg = @is_poheader-purch_org
                  AND a~lifnr = @is_poheader-vendor
                  AND a~werks IN @lr_plant
                  AND a~srvpos IN @lr_base_service
                  AND ( b~asktx IN @lr_servicetext OR
                        a~srvpos IN @lr_servicenr )
                  AND b~spras = 'D'.
      ENDIF.

      CHECK lt_additional_services IS NOT INITIAL.


      LOOP AT lt_additional_services INTO DATA(ls_add_data).
        DATA: ls_servicegeneraldata TYPE bapisrv,
              lt_return             TYPE TABLE OF bapiret2.

        CLEAR: ls_servicegeneraldata.

        CALL FUNCTION 'BAPI_SERVICE_GET_DETAIL'
          EXPORTING
            servicenumber      = ls_add_data-srvpos
          IMPORTING
            servicegeneraldata = ls_servicegeneraldata
          TABLES
            return             = lt_return.

        SELECT extses
          FROM zmm_ses_extvend
          INTO @DATA(lv_ext_ses)
          WHERE suppl = @is_poheader-vendor AND intses = @ls_add_data-srvpos.
        ENDSELECT.

        CLEAR ls_entityset.
        ls_entityset-po_number = ev_purchaseorder.
        ls_entityset-service_number = ls_add_data-srvpos.
        ls_entityset-service_text = ls_add_data-asktx.
        ls_entityset-vendor_number = is_poheader-vendor.
        ls_entityset-vendor_service_number = lv_ext_ses.
        ls_entityset-unit = ls_servicegeneraldata-base_uom.
        APPEND ls_entityset TO et_entityset.

      ENDLOOP.


    ENDIF.



  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_GAS_DPC_EXT->BOMMATERIALSET_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_BOMMATERIAL
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD bommaterialset_get_entityset.

    TYPES: tr_reserv_no TYPE RANGE OF rsnum,
           tr_matnr     TYPE RANGE OF matnr.

    DATA: lt_items     TYPE TABLE OF bapiekpo,
          lt_schedules TYPE TABLE OF bapieket,
          lt_comps     TYPE TABLE OF mdsb,
          lt_mat_info  TYPE TABLE OF makt,
          lv_po_number TYPE bapiekko-po_number,
          lt_pos       TYPE TABLE OF stpox,
          lv_matnr     TYPE mara-matnr,
          lt_reserv_no TYPE tr_reserv_no,
          lv_wa_reserv TYPE LINE OF tr_reserv_no,
          lt_matnr     TYPE tr_matnr,
          lv_wa_matnr  TYPE LINE OF tr_matnr,
          lt_entityset TYPE z_cl_mm_ses_base_mpc=>tt_bommaterial,
          lv_entity    TYPE z_cl_mm_ses_base_mpc=>ts_bommaterial.

    READ TABLE it_filter_select_options ASSIGNING FIELD-SYMBOL(<ls_selopt>) WITH KEY property = 'PoNumber'.

    CHECK sy-subrc = 0.

    READ TABLE <ls_selopt>-select_options ASSIGNING FIELD-SYMBOL(<ls_key>) INDEX 1.

    CHECK sy-subrc = 0.

    lv_po_number = <ls_key>-low.

    " Getting item and schedule information from purchase order

    CALL FUNCTION 'BAPI_PO_GETDETAIL'
      EXPORTING
        purchaseorder     = lv_po_number
        items             = abap_true
        schedules         = abap_true
      TABLES
        po_items          = lt_items
        po_item_schedules = lt_schedules.

    " Creating a range table using the reservation number

    LOOP AT lt_schedules INTO DATA(lv_schedule).
      CLEAR lv_wa_reserv.
      lv_wa_reserv-sign = 'I'.
      lv_wa_reserv-option = 'EQ'.
      lv_wa_reserv-low = lv_schedule-reserv_no.
      INSERT lv_wa_reserv INTO TABLE lt_reserv_no.
    ENDLOOP.

    " Getting information from the mdsb table using the reservation range table

    SELECT *
      FROM mdsb
      INTO TABLE @lt_comps
      WHERE rsnum IN @lt_reserv_no.

    " Creating a new material range table using the provided material numbers from mdsb table

    LOOP AT lt_comps INTO DATA(lv_comp).
      CLEAR lv_wa_matnr.
      lv_wa_matnr-sign = 'I'.
      lv_wa_matnr-option = 'EQ'.
      lv_wa_matnr-low = lv_comp-matnr.
      INSERT lv_wa_matnr INTO TABLE lt_matnr.
    ENDLOOP.

    " Getting material information

    SELECT *
      FROM makt
      INTO TABLE @lt_mat_info
      WHERE matnr IN @lt_matnr.

    " Fill returning entity

    LOOP AT lt_comps INTO lv_comp.
      CLEAR lv_entity.

      READ TABLE lt_schedules INTO lv_schedule WITH KEY reserv_no = lv_comp-rsnum.
      READ TABLE lt_mat_info INTO DATA(lv_mat_into) WITH KEY matnr = lv_comp-matnr.
      READ TABLE lt_items INTO DATA(lv_pos_info) WITH KEY po_item = lv_schedule-po_item.

      lv_entity-material_number = lv_comp-matnr.
      lv_entity-material_name = lv_mat_into-maktx.
      lv_entity-amount = lv_comp-erfmg.
      lv_entity-unit = lv_comp-meins.
      lv_entity-po_number = lv_po_number.
      lv_entity-po_position = lv_schedule-po_item.
      lv_entity-material_pos = lv_comp-rspos.

      CONCATENATE lv_schedule-po_item '-' lv_pos_info-material lv_pos_info-short_text INTO lv_entity-po_position_text SEPARATED BY space.

      INSERT lv_entity INTO TABLE lt_entityset.
    ENDLOOP.

    et_entityset = lt_entityset.

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_GAS_DPC_EXT->GET_EKGRP
* +-------------------------------------------------------------------------------------------------+
* | [<-()] RV_EKGRP                       TYPE        EKGRP
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD get_ekgrp.
    SELECT SINGLE cvalue FROM zmm_ses_cust
      INTO rv_ekgrp
      WHERE ckey EQ 'EkGroupGas'.
  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_GAS_DPC_EXT->GET_EKORG
* +-------------------------------------------------------------------------------------------------+
* | [<-()] RV_EKORG                       TYPE        EKORG
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD get_ekorg.
    SELECT SINGLE cvalue FROM zmm_ses_cust
      INTO rv_ekorg
      WHERE ckey EQ 'EkOrgGas'.
  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Private Method Z_CL_MM_SES_GAS_DPC_EXT->GET_FLAG_AUTOMAT_RELEASE
* +-------------------------------------------------------------------------------------------------+
* | [<-()] RV_CVALUE                      TYPE        ZMM_SES_TVALUE
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD get_flag_automat_release.
    SELECT SINGLE cvalue  FROM zmm_ses_cust
                          INTO rv_cvalue
                          WHERE ckey = 'AutomaticApproval'.
  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Private Method Z_CL_MM_SES_GAS_DPC_EXT->POST_GOOD_RECEIPT
* +-------------------------------------------------------------------------------------------------+
* | [--->] IM_DEEP_ENTITY                 TYPE        ZMM_SES_DEEP_ENTITY_S
* | [--->] IM_POITEM                      TYPE        BAPIMEPOITEM_TP
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD post_good_receipt.
    DATA:

      ls_goodsmvt_header  TYPE bapi2017_gm_head_01,
      ls_goodsmvt_code    TYPE bapi2017_gm_code,
      ls_goodsmvt_item    TYPE bapi2017_gm_item_create,
      lt_goodsmvt_item    TYPE STANDARD TABLE OF bapi2017_gm_item_create,
      lv_line_id          TYPE bapi2017_gm_item_create-line_id VALUE '000001',
      lv_line_id_parent   TYPE bapi2017_gm_item_create-line_id VALUE '000001',
      lt_return           TYPE STANDARD TABLE OF bapiret2,
      lv_testrun          TYPE bapi2017_gm_gen-testrun,
      ls_goodsmvt_headret TYPE bapi2017_gm_head_ret,
      lt_services_copy    TYPE zmm_ses_service_t.

    "Tobias Schießl, only one GR item for each PO position
    lt_services_copy = im_deep_entity-toservices.
    DELETE ADJACENT DUPLICATES FROM lt_services_copy COMPARING po_position.

    LOOP AT lt_services_copy INTO DATA(ls_items).
      TRY.
          "Tobias Schießl, CR6 - Enter amount for used BOM components
          CLEAR: ls_goodsmvt_item.
          DATA(ls_poit) = im_poitem[ po_item = ls_items-po_position ].

          LOOP AT im_deep_entity-tobommaterials ASSIGNING FIELD-SYMBOL(<ls_bom_material>) WHERE po_position = ls_items-po_position AND amount NE 0.
            ADD 1 TO lv_line_id.

            ls_goodsmvt_item-plant = ls_poit-plant.
            ls_goodsmvt_item-entry_qnt = <ls_bom_material>-amount.
            ls_goodsmvt_item-entry_uom = <ls_bom_material>-unit.
            ls_goodsmvt_item-material = <ls_bom_material>-material_number.

            ls_goodsmvt_item-line_id = lv_line_id.
            ls_goodsmvt_item-parent_id = lv_line_id_parent.

            APPEND ls_goodsmvt_item TO lt_goodsmvt_item.
          ENDLOOP.

          IF sy-subrc NE 0.
            "No components provided - continue with next material position
            CONTINUE.
          ENDIF.

          CLEAR: ls_goodsmvt_item.

          ls_goodsmvt_item-line_id = lv_line_id_parent.

          ls_goodsmvt_item-po_number = im_deep_entity-po_number.
          ls_goodsmvt_item-po_item = ls_items-po_position.
          ls_goodsmvt_item-move_type = '101'.
          ls_goodsmvt_item-mvt_ind = 'B'.
          ls_goodsmvt_item-plant = ls_poit-plant.
          ls_goodsmvt_item-stge_loc = ls_poit-stge_loc.
          ls_goodsmvt_item-entry_qnt = ls_poit-quantity.
          ls_goodsmvt_item-entry_uom = ls_poit-po_unit.
          ls_goodsmvt_item-material = ls_poit-material.
          APPEND ls_goodsmvt_item TO lt_goodsmvt_item.

          lv_line_id_parent = lv_line_id + 1.
          ADD 1 TO lv_line_id.

        CATCH cx_sy_itab_line_not_found.
      ENDTRY.
    ENDLOOP.
    ls_goodsmvt_header-doc_date = sy-datum.
    ls_goodsmvt_header-pstng_date = sy-datum.
    ls_goodsmvt_code = '01'.

    CALL FUNCTION 'BAPI_GOODSMVT_CREATE'
      EXPORTING
        goodsmvt_header  = ls_goodsmvt_header
        goodsmvt_code    = ls_goodsmvt_code
        testrun          = lv_testrun
      IMPORTING
        goodsmvt_headret = ls_goodsmvt_headret
      TABLES
        goodsmvt_item    = lt_goodsmvt_item
        return           = lt_return.

    IF line_exists( lt_return[ type = 'E' ] ).

      DATA(lr_msg_cont) = /iwbep/cl_mgw_msg_container=>get_mgw_msg_container( ).


      lr_msg_cont->add_messages_from_bapi(
        EXPORTING
          it_bapi_messages          = lt_return    " Return parameter table
      ).
      RAISE EXCEPTION TYPE /iwbep/cx_mgw_busi_exception
        EXPORTING
          message_container = lr_msg_cont.
    ENDIF.


  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_GAS_DPC_EXT->PURCHASEORDEROVE_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_PURCHASEORDEROVERVIEW
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD purchaseorderove_get_entityset.
    "The data returned is a combination of the purchase order head and position data
    "Therefore, check the corresponding GET_ENTITY method for purchase order in the base service and GET_ENTITYSET method
    "for purchase order positions in this child service

    "No filters need to be considered here (only return purchase orders with at least one incomplete item)
    "However, you still need to check if the request is executed by a vendor by checking the user parameter LIF
    "If so, only return purchase orders that are assigned to the vendor currently logged in
    "See the GET_ENTITYSET method for purchase orders in the base service therefore

    DATA: lv_username       TYPE sy-uname,
          lt_user_return    TYPE TABLE OF bapiret2,
          lt_user_parms     TYPE TABLE OF bapiparam,
          lv_user_lif_parm  TYPE bapiparam,
          lt_posover_return TYPE z_cl_mm_ses_base_mpc=>tt_purchaseorderoverview,
          lv_posover_item   TYPE z_cl_mm_ses_base_mpc=>ts_purchaseorderoverview,
          lr_ekorg          TYPE RANGE OF ekorg,
          lr_ekgrp          TYPE RANGE OF ekgrp.

    DATA: ls_filter         LIKE LINE OF it_filter_select_options,
          lr_ponumber       TYPE RANGE OF char20,
          lr_materialnumber TYPE RANGE OF char20.

    lv_username = sy-uname.

    CALL FUNCTION 'BAPI_USER_GET_DETAIL'
      EXPORTING
        username  = lv_username             " User Name
      TABLES
        parameter = lt_user_parms                  " Table with User Parameters
        return    = lt_user_return.                 " Return Structure

    READ TABLE lt_user_parms INTO lv_user_lif_parm WITH KEY parid = 'LIF'.

    TYPES: tr_user_supplnr TYPE RANGE OF ekko-lifnr,
           BEGIN OF ls_poitem,                " General return information
             po_number    TYPE ekko-ebeln,
             po_item      TYPE ekpo-ebelp,
             matnr        TYPE ekpo-matnr,
             matn         TYPE ekpo-txz01,
             ekgrp        TYPE ekko-ekgrp,
             supplier     TYPE lifnr,
             cdate        TYPE aedat,
             reqnr        TYPE banfn,
             amount       TYPE bstmg,
             unit         TYPE meins,
             deldate      TYPE eindt,
             user_created TYPE ernam,
           END OF ls_poitem,
           BEGIN OF ls_pgr_name,              " purchaser group, name and phone
             ekgrp      TYPE ekko-ekgrp,
             purch_name TYPE eknam,
             tel        TYPE ektel,
           END OF ls_pgr_name,
           BEGIN OF ls_suppl_name,            " suplier number and name
             lifnr TYPE lifnr,
             name  TYPE name1,
           END OF ls_suppl_name,
           BEGIN OF ls_user_name,
             user_id       TYPE ernam,
             user_fullname TYPE ad_namtext,
           END OF ls_user_name,
           tr_ekgrp    TYPE RANGE OF ekgrp,      " range table for all purchaser-groups
           tr_suppl    TYPE RANGE OF lifnr,      " range table for all suppliers
           tr_username TYPE RANGE OF ernam.

    DATA: lt_user_suppl    TYPE tr_user_supplnr,
          lv_wa_user_suppl TYPE LINE OF tr_user_supplnr,
          lt_po_temp       TYPE TABLE OF ls_poitem,
          lv_po_temp       TYPE ls_poitem,
          lt_pgrps         TYPE tr_ekgrp,
          lv_wa_gprps      TYPE LINE OF tr_ekgrp,
          lt_pgrps_name    TYPE TABLE OF ls_pgr_name,
          lt_suppl         TYPE tr_suppl,
          lv_wa_suppl      TYPE LINE OF tr_suppl,
          lt_suppl_name    TYPE TABLE OF ls_suppl_name,
          lt_userids       TYPE tr_username,
          lv_wa_username   TYPE LINE OF tr_username,
          lt_userid_name   TYPE TABLE OF ls_user_name.

    IF lv_user_lif_parm IS NOT INITIAL.       " request is send with 'LIF' parameter in user
      CLEAR lv_wa_user_suppl.
      lv_wa_user_suppl-sign = 'I'.
      lv_wa_user_suppl-option = 'EQ'.
      lv_wa_user_suppl-low = lv_user_lif_parm-parva.
      APPEND lv_wa_user_suppl TO lt_user_suppl.
    ENDIF.

    DATA(lv_ekorg) = me->get_ekorg( ).
    APPEND VALUE #( sign = 'I' option = 'EQ' low = lv_ekorg ) TO lr_ekorg.
    DATA(lv_ekgrp) = me->get_ekgrp( ).
    APPEND VALUE #( sign = 'I' option = 'EQ' low = lv_ekgrp ) TO lr_ekgrp.

    "Get all specified filters
    TRY .
        ls_filter = it_filter_select_options[ property = 'PoNumber' ].
        lr_ponumber = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'MaterialNumber' ].
        lr_materialnumber = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.

    SELECT a~ebeln AS po_number, b~ebelp AS po_item, b~matnr AS matnr, b~txz01 AS matn, a~ekgrp, a~lifnr AS supplier,
          a~aedat AS cdate, b~banfn AS reqnr, b~menge AS amount, b~meins AS unit, c~eindt AS deldate, a~ernam AS user_created
        FROM ekko AS a
        INNER JOIN ekpo AS b ON a~ebeln = b~ebeln
        LEFT JOIN eket AS c ON b~ebeln = c~ebeln AND b~ebelp = c~ebelp
        INTO CORRESPONDING FIELDS OF TABLE @lt_po_temp UP TO 1000 ROWS
        WHERE a~lifnr IN @lt_user_suppl AND
              b~elikz NOT LIKE 'X' AND
              b~matnr NOT LIKE '' AND
              a~ekorg IN @lr_ekorg AND
              a~ekgrp IN @lr_ekgrp AND
              a~bsart EQ 'NB' AND
              a~ebeln IN @lr_ponumber AND
              b~matnr IN @lr_materialnumber.

    LOOP AT lt_po_temp INTO lv_po_temp.
      CLEAR: lv_wa_gprps, lv_wa_suppl, lv_wa_username.
      lv_wa_gprps-sign = 'I'.
      lv_wa_gprps-option = 'EQ'.
      lv_wa_gprps-low = lv_po_temp-ekgrp.
      APPEND lv_wa_gprps TO lt_pgrps.
      lv_wa_suppl-sign = 'I'.
      lv_wa_suppl-option = 'EQ'.
      lv_wa_suppl-low = lv_po_temp-supplier.
      APPEND lv_wa_suppl TO lt_suppl.
      lv_wa_username-sign = 'I'.
      lv_wa_username-option = 'EQ'.
      lv_wa_username-low = lv_po_temp-user_created.
      APPEND lv_wa_username TO lt_userids.
    ENDLOOP.

    SELECT ekgrp, eknam AS purch_name, ektel AS tel
      FROM t024
      INTO CORRESPONDING FIELDS OF TABLE @lt_pgrps_name
      WHERE ekgrp IN @lt_pgrps.

    SELECT lifnr, name1 AS name
      FROM lfa1
      INTO CORRESPONDING FIELDS OF TABLE @lt_suppl_name
      WHERE lifnr IN @lt_suppl.

    SELECT bname AS user_id, name_textc AS user_fullname
      FROM user_addr
      INTO CORRESPONDING FIELDS OF TABLE @lt_userid_name
      WHERE bname IN @lt_userids.

    LOOP AT lt_po_temp INTO lv_po_temp.
      CLEAR lv_posover_item.
      DATA: lv_purch TYPE ls_pgr_name,
            lv_suppl TYPE ls_suppl_name,
            lv_user  TYPE ls_user_name.

      lv_posover_item-po_number = lv_po_temp-po_number.
      lv_posover_item-pos = lv_po_temp-po_item.
      lv_posover_item-material_number = lv_po_temp-matnr.
      lv_posover_item-material_name = lv_po_temp-matn.
      lv_posover_item-creation_date = lv_po_temp-cdate.
      lv_posover_item-requisition_number = lv_po_temp-reqnr.
      lv_posover_item-amount = lv_po_temp-amount.
      lv_posover_item-unit = lv_po_temp-unit.
      lv_posover_item-delivery_date = lv_po_temp-deldate.

      READ TABLE lt_pgrps_name INTO lv_purch WITH KEY ekgrp = lv_po_temp-ekgrp.
      lv_posover_item-purchaser_name = lv_purch-purch_name.
      lv_posover_item-contact_person_name = lv_purch-purch_name.
      lv_posover_item-contact_person_phone = lv_purch-tel.

      READ TABLE lt_suppl_name INTO lv_suppl WITH KEY lifnr = lv_po_temp-supplier.
      lv_posover_item-vendor_name = lv_suppl-name.
      lv_posover_item-vendor_number = lv_suppl-lifnr.

      READ TABLE lt_userid_name INTO lv_user WITH KEY user_id = lv_po_temp-user_created.
      lv_posover_item-purchaser_name = lv_user-user_fullname.

      INSERT lv_posover_item INTO TABLE lt_posover_return.
    ENDLOOP.

    SORT lt_posover_return BY po_number ASCENDING POS ASCENDING.

    et_entityset = lt_posover_return.

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_GAS_DPC_EXT->PURCHASEORDERPOS_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_PURCHASEORDERPOSITION
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD purchaseorderpos_get_entityset.
    "Get purchase order items for the given purchase order (PO number is provided in IT_KEY_TAB)
    "Use BAPI_PO_GETDETAIL1 to get the items of the PO
    "For each item found, return the following information:
    "- PO number
    "- Item position within the PO
    "- Material number
    "- Material short text
    "- Amount that was ordered
    "- Unit of the ordered amount
    "- Delivery date

    "Note the structure of the purchase order items described below:
    "There are always 2 items that belong together
    "- The first one describes the material
    "- The second one describes the services that have been purchased to do with that material
    "As a result, you need to combine two items of the PO to one entity in ET_ENTITYSET


    DATA:
      ev_purchaseorder  TYPE  bapimepoheader-po_number,
      rt_return         TYPE TABLE OF  bapiret2,
      rt_poitem         TYPE TABLE OF  bapimepoitem,
      rt_poaddrdelivery TYPE TABLE OF  bapimepoaddrdelivery,
      rt_poschedule     TYPE TABLE OF  bapimeposchedule.

    TRY .
*        DATA(ls_filter) = it_filter_select_options[ property = 'PoNumber' ].
*        ev_purchaseorder = ls_filter-select_options[ 1 ]-low.

        ev_purchaseorder = it_key_tab[ name = 'PoNumber' ]-value .

      CATCH cx_sy_itab_line_not_found.
    ENDTRY.

    CHECK ev_purchaseorder IS NOT INITIAL.

    CALL FUNCTION 'BAPI_PO_GETDETAIL1'
      EXPORTING
        purchaseorder  = ev_purchaseorder
*       ACCOUNT_ASSIGNMENT       = ' '
*       ITEM_TEXT      = ' '
*       HEADER_TEXT    = ' '
*       DELIVERY_ADDRESS         = ' '
*       VERSION        = ' '
*       SERVICES       = ' '
*       SERIALNUMBERS  = ' '
*       INVOICEPLAN    = ' '
*     IMPORTING
*       POHEADER       =
*       POEXPIMPHEADER =
      TABLES
        return         = rt_return
        poitem         = rt_poitem
        poaddrdelivery = rt_poaddrdelivery
        poschedule     = rt_poschedule
*       POACCOUNT      =
*       POCONDHEADER   =
*       POCOND         =
*       POLIMITS       =
*       POCONTRACTLIMITS         =
*       POSERVICES     =
*       POSRVACCESSVALUES        =
*       POTEXTHEADER   =
*       POTEXTITEM     =
*       POEXPIMPITEM   =
*       POCOMPONENTS   =
*       POSHIPPINGEXP  =
*       POHISTORY      =
*       POHISTORY_TOTALS         =
*       POCONFIRMATION =
*       ALLVERSIONS    =
*       POPARTNER      =
*       EXTENSIONOUT   =
*       SERIALNUMBER   =
*       INVPLANHEADER  =
*       INVPLANITEM    =
*       POHISTORY_MA   =
      .
    DATA: ls_enityset LIKE LINE OF et_entityset.

    SORT rt_poitem BY po_item ASCENDING.

    LOOP AT rt_poitem INTO DATA(ls_poitem).
      IF sy-tabix MOD 2 = 0.
        CONTINUE.
      ELSE.
        ls_enityset-po_number =  ev_purchaseorder.
        ls_enityset-pos = ls_poitem-po_item.
        ls_enityset-material_number = ls_poitem-material.
        ls_enityset-material_name = ls_poitem-short_text.
        ls_enityset-amount = ls_poitem-quantity.
        ls_enityset-unit = ls_poitem-po_unit.
*        ls_enityset-plan_date = sy-datum.  "To be changed
        TRY.

            DATA(lv_delivery_date) = rt_poschedule[ po_item = ls_poitem-po_item ]-delivery_date.
            ls_enityset-delivery_date  =   lv_delivery_date+6(4) &&  lv_delivery_date+3(2) && lv_delivery_date(2).
          CATCH cx_sy_itab_line_not_found.
        ENDTRY.
        APPEND ls_enityset TO et_entityset.
      ENDIF.
    ENDLOOP.



  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_GAS_DPC_EXT->PURCHASEORDERSET_GET_ENTITY
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IO_REQUEST_OBJECT              TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY(optional)
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY(optional)
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [<---] ER_ENTITY                      TYPE        Z_CL_MM_SES_BASE_MPC=>TS_PURCHASEORDER
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_ENTITY_CNTXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD purchaseorderset_get_entity.

    "Get the required head data for a selected purchase order - the PO number is provided in IT_KEY_TAB
    "Return the following information for the PO:
    "- The purchaser name (from PO) = Name of the purchasing group
    "- The contact person name and contact data (from the PO partner list)
    "- The requisition number that the PO is based upon (from the PO items)

    TYPES: BEGIN OF ls_purchaser,
             group TYPE ekgrp,
             name  TYPE eknam,
             phone TYPE ektel,
           END OF ls_purchaser.


    " Data declaration

    DATA: lv_po_number       TYPE ebeln,                    " PO - Number
          lt_po_partner      TYPE TABLE OF bapiekkop,       " Partners
          lv_po_partner      TYPE bapiekkop,                " specific Partner
          lv_po_header       TYPE   bapimepoheader,         " PO - Header
          lt_po_items        TYPE TABLE OF bapimepoitem,    " PO - Items
          lv_po_item         TYPE bapimepoitem,             " specific item
          lv_po_purchaser    TYPE ls_purchaser,             " purchaser name
          lv_vendor_general  TYPE bapivendor_04,            " general vendor
          lv_creator_address TYPE   bapiaddr3,
          lv_creator_return  TYPE TABLE OF bapiret2.

    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<ls_key>) WITH KEY name = 'PoNumber'.

    CHECK <ls_key> IS ASSIGNED.

    lv_po_number = <ls_key>-value.

    " getting header and partners

    CALL FUNCTION 'BAPI_PO_GETDETAIL1'            " documentation: https://www.sapdatasheet.org/abap/func/bapi_po_getdetail1.html
      EXPORTING
        purchaseorder = lv_po_number
      IMPORTING
        poheader      = lv_po_header              " assigning PO-headerdata
      TABLES
        popartner     = lt_po_partner             " assinging partners
        poitem        = lt_po_items.               " assinging po items

    CALL FUNCTION 'BAPI_USER_GET_DETAIL'
      EXPORTING
        username = lv_po_header-created_by                " User Name
      IMPORTING
        address  = lv_creator_address
      tables
        return   = lv_creator_return                 " Return Structure
      .

    READ TABLE lt_po_items INTO lv_po_item INDEX 1.

    SELECT SINGLE eknam AS name, ekgrp AS group, ektel AS phone
      INTO CORRESPONDING FIELDS OF @lv_po_purchaser
      FROM t024
      WHERE ekgrp = @lv_po_header-pur_group.

    " getting supplier general details

    CALL FUNCTION 'BAPI_VENDOR_GETDETAIL'
      EXPORTING
        vendorno      = lv_po_header-vendor
      IMPORTING
        generaldetail = lv_vendor_general.      " assinging contact details general details

    "**********************************************************************
    " Returning Values
    "**********************************************************************
    er_entity-po_number = lv_po_number.
    er_entity-vendor_number = lv_po_header-vendor.
    er_entity-vendor_name = lv_vendor_general-name.
    er_entity-creation_date = lv_po_header-creat_date.
    er_entity-purchaser_name = lv_creator_address-fullname.
    er_entity-contact_person_name = lv_po_purchaser-name.
    er_entity-contact_person_phone = lv_po_purchaser-phone.
    er_entity-requisition_number = lv_po_item-preq_no.

  ENDMETHOD.
ENDCLASS.